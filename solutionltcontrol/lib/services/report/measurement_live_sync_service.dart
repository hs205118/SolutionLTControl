import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../api/monitor_board_api.dart';

class MeasurementLiveSyncService {
  MeasurementLiveSyncService(this.api);

  final MonitorBoardApi api;

  Future<Map<String, dynamic>> syncOnce({
    required int sessionId,
    required String consumerDeviceId,
    required String clientInstanceId,
    required List<int> streamIds,
  }) async {
    if (streamIds.isEmpty) return const {'has_more': false, 'streams': []};
    final db = await _open(sessionId);
    try {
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
          final checksum =
              sha256.convert(utf8.encode(jsonEncode(records))).toString();
          if (checksum != stream['checksum']) {
            throw const FormatException('实时同步数据校验失败');
          }
          for (final record in records) {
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
    } finally {
      await db.close();
    }
  }

  Future<List<Map<String, Object?>>> readAfter({
    required int sessionId,
    required int streamId,
    int afterSeq = 0,
    int limit = 1000,
  }) async {
    final db = await _open(sessionId);
    try {
      return db.query(
        'measurement_records',
        where: 'stream_id = ? AND seq > ?',
        whereArgs: [streamId, afterSeq],
        orderBy: 'seq',
        limit: limit,
      );
    } finally {
      await db.close();
    }
  }

  Future<List<Map<String, dynamic>>> readRecent({
    required int sessionId,
    required int streamId,
    int limit = 1000,
  }) async {
    final db = await _open(sessionId);
    try {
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
    } finally {
      await db.close();
    }
  }

  Future<void> remove(int sessionId) async {
    final file = File(await _path(sessionId));
    if (await file.exists()) await file.delete();
  }

  Future<Database> _open(int sessionId) async => databaseFactory.openDatabase(
        await _path(sessionId),
        options: OpenDatabaseOptions(
          version: 1,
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
        ),
      );

  Future<String> _path(int sessionId) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(documents.path, 'cache', 'live'));
    await directory.create(recursive: true);
    return p.join(directory.path, 'session_${sessionId}_live.sqlite');
  }
}
