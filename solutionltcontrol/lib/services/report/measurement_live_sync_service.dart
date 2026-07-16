import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:synchronized/synchronized.dart';

import '../api/monitor_board_api.dart';

Object? _canonicalJsonValue(Object? value) {
  if (value is Map) {
    final sorted = SplayTreeMap<String, Object?>();
    value.forEach((key, nestedValue) {
      sorted[key.toString()] = _canonicalJsonValue(nestedValue);
    });
    return sorted;
  }
  if (value is List) {
    return value.map(_canonicalJsonValue).toList(growable: false);
  }
  return value;
}

String measurementRecordsChecksum(List<Map<String, dynamic>> records) {
  // 修改时间：2026-07-15  修改原因：增量同步的 SHA-256 不能依赖
  // JSON 对象字段顺序。Flask 输出响应时会重排键，若 Flutter 直接对
  // 收到的 Map 编码，就可能与服务端的插入顺序校验值不同，从而
  // 拒绝所有本地采集数据并一直显示“暂无设备数据”。递归按键
  // 排序后再编码，与服务端 sha256-json-c14n-v1 规则保持一致。
  final canonicalJson = jsonEncode(_canonicalJsonValue(records));
  return sha256.convert(utf8.encode(canonicalJson)).toString();
}

class MeasurementLocalStats {
  final int count;
  final double? min;
  final double? max;
  final double? avg;
  final int decimalPlaces;

  const MeasurementLocalStats({
    required this.count,
    this.min,
    this.max,
    this.avg,
    this.decimalPlaces = 0,
  });
}

class MeasurementLiveSyncService {
  MeasurementLiveSyncService(this.api);

  final MonitorBoardApi api;

  // sqflite 默认按数据库路径返回同一个 singleInstance。远程采集页的多个
  // 3 秒刷新任务可能同时访问同一会话文件；其中一个任务 close 后，其他任务
  // 持有的其实是同一个句柄，继续查询就会抛出 error_database_closed。
  // 锁必须在所有 service 实例之间共享，才能覆盖主卡片、详情页和定时刷新。
  static final Map<int, Lock> _sessionLocks = <int, Lock>{};

  static Lock _sessionLock(int sessionId) =>
      _sessionLocks.putIfAbsent(sessionId, Lock.new);

  Future<T> _withSessionDatabase<T>(
    int sessionId,
    Future<T> Function(Database db) operation,
  ) {
    return _sessionLock(sessionId).synchronized(() async {
      final db = await _open(sessionId);
      try {
        return await operation(db);
      } finally {
        await db.close();
      }
    });
  }

  // 修改时间：2026-07-15  修改原因：单次增量同步可能受
  // max_records/max_bytes 限制而只返回部分数据。远程采集统计必须基于
  // 完整会话，因此持续按本地游标追取，直到服务端明确返回无更多数据。
  // maxPages 仅是防御异常服务端永久返回 has_more 的安全阀；下一个刷新
  // 周期会继续从已提交游标追平，不会丢数据。
  Future<Map<String, dynamic>> syncUntilCaughtUp({
    required int sessionId,
    required String consumerDeviceId,
    required String clientInstanceId,
    required List<int> streamIds,
    int maxPages = 100,
  }) async {
    if (streamIds.isEmpty) return const {'has_more': false, 'streams': []};
    return _withSessionDatabase(sessionId, (db) async {
      Map<String, dynamic> response = const {
        'has_more': false,
        'streams': <Map<String, dynamic>>[],
      };
      for (var page = 0; page < maxPages; page++) {
        response = await _syncOnce(
          db: db,
          sessionId: sessionId,
          consumerDeviceId: consumerDeviceId,
          clientInstanceId: clientInstanceId,
          streamIds: streamIds,
        );
        if (response['has_more'] != true) break;
      }
      return response;
    });
  }

  Future<Map<String, dynamic>> syncOnce({
    required int sessionId,
    required String consumerDeviceId,
    required String clientInstanceId,
    required List<int> streamIds,
  }) async {
    if (streamIds.isEmpty) return const {'has_more': false, 'streams': []};
    return _withSessionDatabase(
      sessionId,
      (db) => _syncOnce(
        db: db,
        sessionId: sessionId,
        consumerDeviceId: consumerDeviceId,
        clientInstanceId: clientInstanceId,
        streamIds: streamIds,
      ),
    );
  }

  Future<Map<String, dynamic>> _syncOnce({
    required Database db,
    required int sessionId,
    required String consumerDeviceId,
    required String clientInstanceId,
    required List<int> streamIds,
  }) async {
    final cursors = <Map<String, dynamic>>[];
    for (final streamId in streamIds) {
      final rows = await db.query(
        'sync_cursors',
        where: 'stream_id = ?',
        whereArgs: [streamId],
        limit: 1,
      );
      cursors.add({
        'stream_id': streamId,
        'acked_seq': rows.isEmpty ? 0 : rows.first['acked_seq'],
      });
    }
    final response = await api.syncMeasurements({
      'session_id': sessionId,
      'consumer_device_id': consumerDeviceId,
      'client_instance_id': clientInstanceId,
      'max_records': 5000,
      'max_bytes': 1024 * 1024,
      'streams': cursors,
    });
    final streams = ((response['streams'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    await db.transaction((txn) async {
      for (final stream in streams) {
        final streamId = (stream['stream_id'] as num).toInt();
        final records = ((stream['records'] as List?) ?? const [])
            .cast<Map<String, dynamic>>();
        final checksum = measurementRecordsChecksum(records);
        if (checksum != stream['checksum']) {
          throw const FormatException('实时同步数据校验失败');
        }
        for (final record in records) {
          final payload =
              (record['payload_json'] as Map?)?.cast<String, dynamic>();
          await txn.insert(
            'measurement_records',
            {
              'stream_id': streamId,
              'seq': (record['seq'] as num).toInt(),
              'collect_time_ms': (record['collect_time_ms'] as num).toInt(),
              'receive_time_ms': (record['receive_time_ms'] as num).toInt(),
              'payload_base64': record['payload']?.toString() ?? '',
              'payload_json': record['payload_json'] == null
                  ? null
                  : jsonEncode(record['payload_json']),
              'crc32': record['crc32'],
              // 修改时间：2026-07-15  修改原因：保留结构化 payload
              // 供历史表格还原，同时单独存数值列供 SQLite 对完整会话
              // 执行高效累计统计，避免每 3 秒在 Dart 层解析所有 JSON。
              'value': (payload?['Value'] as num?)?.toDouble(),
              'decimal_places':
                  (payload?['DecimalPlaces'] as num?)?.toInt() ?? 0,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        // 游标与记录在同一个本地事务中提交，绝不提前 ack。
        await txn.insert(
          'sync_cursors',
          {
            'stream_id': streamId,
            'acked_seq': (stream['to_seq'] as num?)?.toInt() ?? 0,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    return response;
  }

  Future<List<Map<String, Object?>>> readAfter({
    required int sessionId,
    required int streamId,
    int afterSeq = 0,
    int limit = 1000,
  }) async {
    return _withSessionDatabase(
      sessionId,
      (db) => db.query(
        'measurement_records',
        where: 'stream_id = ? AND seq > ?',
        whereArgs: [streamId, afterSeq],
        orderBy: 'seq',
        limit: limit,
      ),
    );
  }

  Future<List<Map<String, dynamic>>> readRecent({
    required int sessionId,
    required int streamId,
    int limit = 1000,
  }) async {
    return _withSessionDatabase(sessionId, (db) async {
      final rows = await db.rawQuery(
        '''
          SELECT payload_json
          FROM (
            SELECT seq, payload_json
            FROM measurement_records
            WHERE stream_id = ?
            ORDER BY seq DESC
            LIMIT ?
          )
          ORDER BY seq
        ''',
        [streamId, limit.clamp(1, 1000)],
      );
      return rows
          .map((row) => row['payload_json'])
          .whereType<String>()
          .map((value) => (jsonDecode(value) as Map).cast<String, dynamic>())
          .toList(growable: false);
    });
  }

  Future<MeasurementLocalStats> readStats({
    required int sessionId,
    required int streamId,
  }) async {
    return _withSessionDatabase(sessionId, (db) async {
      // 修改时间：2026-07-15  修改原因：展示表格最多读取最近
      // 1000 条以控制 UI 内存，但统计必须聚合本地 SQLite 已同步的
      // 全部记录，不得再用最近窗口的 rows.length 代替总记录数。
      final rows = await db.rawQuery(
        '''
          SELECT COUNT(*) AS record_count,
                 MIN(value) AS min_value,
                 MAX(value) AS max_value,
                 AVG(value) AS avg_value,
                 MAX(decimal_places) AS decimal_places
          FROM measurement_records
          WHERE stream_id = ?
        ''',
        [streamId],
      );
      final row = rows.first;
      return MeasurementLocalStats(
        count: (row['record_count'] as num?)?.toInt() ?? 0,
        min: (row['min_value'] as num?)?.toDouble(),
        max: (row['max_value'] as num?)?.toDouble(),
        avg: (row['avg_value'] as num?)?.toDouble(),
        decimalPlaces: (row['decimal_places'] as num?)?.toInt() ?? 0,
      );
    });
  }

  Future<void> remove(int sessionId) async {
    await _sessionLock(sessionId).synchronized(() async {
      final file = File(await _path(sessionId));
      if (await file.exists()) await file.delete();
    });
  }

  Future<Database> _open(int sessionId) async => databaseFactory.openDatabase(
        await _path(sessionId),
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE measurement_records (
                stream_id INTEGER NOT NULL,
                seq INTEGER NOT NULL,
                collect_time_ms INTEGER NOT NULL,
                receive_time_ms INTEGER NOT NULL,
                payload_base64 TEXT NOT NULL,
                payload_json TEXT,
                crc32 INTEGER,
                value REAL,
                decimal_places INTEGER NOT NULL DEFAULT 0,
                PRIMARY KEY(stream_id, seq)
              )
            ''');
            await db.execute('''
              CREATE TABLE sync_cursors (
                stream_id INTEGER PRIMARY KEY,
                acked_seq INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              )
            ''');
          },
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 2) {
              // 修改时间：2026-07-15  修改原因：旧版实时缓存只保存
              // payload_json，无法高效对整次会话执行 MIN/MAX/AVG。升级时增加
              // 数值列并回填现有数据，保证升级后当前会话统计不丢失。
              await db.execute(
                  'ALTER TABLE measurement_records ADD COLUMN value REAL');
              await db.execute(
                  'ALTER TABLE measurement_records ADD COLUMN decimal_places INTEGER NOT NULL DEFAULT 0');
              final legacyRows = await db.query(
                'measurement_records',
                columns: ['stream_id', 'seq', 'payload_json'],
              );
              for (final row in legacyRows) {
                final payloadText = row['payload_json']?.toString();
                if (payloadText == null || payloadText.isEmpty) continue;
                try {
                  final payload =
                      (jsonDecode(payloadText) as Map).cast<String, dynamic>();
                  await db.update(
                    'measurement_records',
                    {
                      'value': (payload['Value'] as num?)?.toDouble(),
                      'decimal_places':
                          (payload['DecimalPlaces'] as num?)?.toInt() ?? 0,
                    },
                    where: 'stream_id = ? AND seq = ?',
                    whereArgs: [row['stream_id'], row['seq']],
                  );
                } catch (_) {
                  // 损坏的旧缓存行保留原文便于追溯，但不参与数值统计。
                }
              }
            }
          },
        ),
      );

  Future<String> _path(int sessionId) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(documents.path, 'cache', 'live'));
    await directory.create(recursive: true);
    return p.join(directory.path, 'session_${sessionId}_live.sqlite');
  }
}
