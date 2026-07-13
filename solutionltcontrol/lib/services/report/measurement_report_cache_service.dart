import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../api/monitor_board_api.dart';
import 'measurement_live_sync_service.dart';

class MeasurementReportCacheService {
  MeasurementReportCacheService(this.api);

  final MonitorBoardApi api;
  final Map<int, Future<File>> _activeDownloads = <int, Future<File>>{};

  Future<File> ensureReady(int sessionId) {
    return _activeDownloads.putIfAbsent(sessionId, () async {
      try {
        return await _downloadAndVerify(sessionId);
      } finally {
        _activeDownloads.remove(sessionId);
      }
    });
  }

  Future<File> _downloadAndVerify(int sessionId) async {
    final manifest = await api.reportManifest(sessionId);
    final version = (manifest['report_version'] as num).toInt();
    final schemaVersion = (manifest['schema_version'] as num).toInt();
    if (schemaVersion > 1) {
      throw UnsupportedError('当前客户端不支持报告结构版本 $schemaVersion');
    }
    final expectedSize = (manifest['file_size'] as num).toInt();
    final expectedSha256 = manifest['sha256'].toString();
    final etag = manifest['etag']?.toString();

    final root = p.join(
      (await getApplicationDocumentsDirectory()).path,
      'reports',
    );
    final sessionDirectory = Directory(p.join(root, 'session_$sessionId'));
    await sessionDirectory.create(recursive: true);
    final report =
        File(p.join(sessionDirectory.path, 'report_v$version.sqlite'));
    final part = File('${report.path}.part');
    final cacheDb = await _openCacheDatabase(root);
    try {
      if (await report.exists() &&
          await report.length() == expectedSize &&
          await _sha256(report) == expectedSha256) {
        await _verifySqlite(report, schemaVersion);
        await _upsertCache(
          cacheDb,
          sessionId: sessionId,
          version: version,
          schemaVersion: schemaVersion,
          path: report.path,
          size: expectedSize,
          sha256Value: expectedSha256,
          status: 'READY',
          downloadedBytes: expectedSize,
        );
        return report;
      }

      if (await report.exists()) await report.delete();
      var downloaded = await part.exists() ? await part.length() : 0;
      if (downloaded > expectedSize) {
        await part.delete();
        downloaded = 0;
      }
      await _upsertCache(
        cacheDb,
        sessionId: sessionId,
        version: version,
        schemaVersion: schemaVersion,
        path: report.path,
        size: expectedSize,
        sha256Value: expectedSha256,
        status: 'DOWNLOADING',
        downloadedBytes: downloaded,
      );

      while (downloaded < expectedSize) {
        final response = await api.openReportDownload(
          sessionId: sessionId,
          version: version,
          startByte: downloaded,
          etag: etag,
        );
        if (response.statusCode == 416) {
          if (await part.exists()) await part.delete();
          downloaded = 0;
          continue;
        }
        if (response.statusCode != 200 && response.statusCode != 206) {
          throw HttpException('报告下载失败: HTTP ${response.statusCode}');
        }
        final append = downloaded > 0 && response.statusCode == 206;
        if (!append) {
          downloaded = 0;
          if (await part.exists()) await part.delete();
        }
        final sink =
            part.openWrite(mode: append ? FileMode.append : FileMode.write);
        try {
          await response.stream.pipe(sink);
        } finally {
          await sink.close();
        }
        final nextLength = await part.length();
        if (nextLength <= downloaded) {
          throw const HttpException('报告下载未取得进展');
        }
        downloaded = nextLength;
        await _upsertCache(
          cacheDb,
          sessionId: sessionId,
          version: version,
          schemaVersion: schemaVersion,
          path: report.path,
          size: expectedSize,
          sha256Value: expectedSha256,
          status: 'DOWNLOADING',
          downloadedBytes: downloaded,
        );
      }

      await _upsertCache(
        cacheDb,
        sessionId: sessionId,
        version: version,
        schemaVersion: schemaVersion,
        path: report.path,
        size: expectedSize,
        sha256Value: expectedSha256,
        status: 'VERIFYING',
        downloadedBytes: downloaded,
      );
      if (downloaded != expectedSize || await _sha256(part) != expectedSha256) {
        if (await part.exists()) await part.delete();
        await _setStatus(cacheDb, sessionId, 'CORRUPT', 0);
        throw const FormatException('报告文件大小或 SHA-256 校验失败');
      }
      await _verifySqlite(part, schemaVersion);
      if (await report.exists()) await report.delete();
      final ready = await part.rename(report.path);
      await _deleteOldVersions(sessionDirectory, version);
      await File(p.join(sessionDirectory.path, 'manifest.json'))
          .writeAsString(jsonEncode(manifest), flush: true);
      await _upsertCache(
        cacheDb,
        sessionId: sessionId,
        version: version,
        schemaVersion: schemaVersion,
        path: ready.path,
        size: expectedSize,
        sha256Value: expectedSha256,
        status: 'READY',
        downloadedBytes: expectedSize,
      );
      await MeasurementLiveSyncService(api).remove(sessionId);
      return ready;
    } catch (error) {
      await _setStatus(
        cacheDb,
        sessionId,
        error is FormatException ? 'CORRUPT' : 'FAILED',
        await part.exists() ? await part.length() : 0,
      );
      rethrow;
    } finally {
      await cacheDb.close();
    }
  }

  Future<void> remove(int sessionId) async {
    final root =
        p.join((await getApplicationDocumentsDirectory()).path, 'reports');
    final directory = Directory(p.join(root, 'session_$sessionId'));
    if (await directory.exists()) await directory.delete(recursive: true);
    final db = await _openCacheDatabase(root);
    try {
      await db.delete('local_report_cache',
          where: 'session_id = ?', whereArgs: [sessionId]);
    } finally {
      await db.close();
    }
  }

  Future<List<Map<String, dynamic>>> readMeasurementRows({
    required int sessionId,
    int? streamId,
    int limit = 1000,
  }) async {
    final report = await ensureReady(sessionId);
    final db = await databaseFactory.openDatabase(
      report.path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      var selectedStream = streamId;
      if (selectedStream == null) {
        final streams =
            await db.query('streams', columns: ['stream_id'], limit: 1);
        if (streams.isEmpty) return const [];
        selectedStream = (streams.first['stream_id'] as num).toInt();
      }
      final rows = await db.rawQuery(
        '''
          SELECT seq, payload
          FROM (
            SELECT seq, payload
            FROM measurement_records
            WHERE stream_id = ?
            ORDER BY seq DESC
            LIMIT ?
          )
          ORDER BY seq
        ''',
        [selectedStream, limit.clamp(1, 5000)],
      );
      return rows.map((row) {
        final payload = row['payload'];
        final bytes = payload is Uint8List
            ? payload
            : Uint8List.fromList((payload as List).cast<int>());
        final decoded = jsonDecode(utf8.decode(bytes));
        return decoded is Map
            ? decoded.cast<String, dynamic>()
            : <String, dynamic>{'Value': decoded};
      }).toList(growable: false);
    } finally {
      await db.close();
    }
  }

  Future<Database> _openCacheDatabase(String root) async {
    await Directory(root).create(recursive: true);
    return databaseFactory.openDatabase(
      p.join(root, 'report_cache.sqlite'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE local_report_cache (
            session_id INTEGER PRIMARY KEY,
            report_version INTEGER NOT NULL,
            schema_version INTEGER NOT NULL,
            local_path TEXT NOT NULL,
            file_size INTEGER NOT NULL,
            sha256 TEXT NOT NULL,
            download_status TEXT NOT NULL,
            downloaded_bytes INTEGER NOT NULL DEFAULT 0,
            last_opened_at INTEGER,
            updated_at INTEGER NOT NULL
          )
        '''),
      ),
    );
  }

  Future<void> _verifySqlite(File file, int schemaVersion) async {
    final db = await databaseFactory.openDatabase(
      file.path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      final integrity = await db.rawQuery('PRAGMA integrity_check');
      if (integrity.isEmpty || integrity.first.values.first != 'ok') {
        throw const FormatException('SQLite integrity_check 失败');
      }
      final meta = await db.query(
        'report_meta',
        columns: ['meta_value'],
        where: 'meta_key = ?',
        whereArgs: ['schema_version'],
        limit: 1,
      );
      if (meta.isEmpty ||
          int.tryParse('${meta.first['meta_value']}') != schemaVersion) {
        throw const FormatException('报告 schema_version 不匹配');
      }
    } finally {
      await db.close();
    }
  }

  Future<String> _sha256(File file) async =>
      (await sha256.bind(file.openRead()).first).toString();

  Future<void> _deleteOldVersions(
      Directory directory, int currentVersion) async {
    await for (final entity in directory.list()) {
      if (entity is File &&
          RegExp(r'report_v\d+\.sqlite$').hasMatch(entity.path) &&
          !entity.path.endsWith('report_v$currentVersion.sqlite')) {
        await entity.delete();
      }
    }
  }

  Future<void> _upsertCache(
    Database db, {
    required int sessionId,
    required int version,
    required int schemaVersion,
    required String path,
    required int size,
    required String sha256Value,
    required String status,
    required int downloadedBytes,
  }) =>
      db.insert(
        'local_report_cache',
        {
          'session_id': sessionId,
          'report_version': version,
          'schema_version': schemaVersion,
          'local_path': path,
          'file_size': size,
          'sha256': sha256Value,
          'download_status': status,
          'downloaded_bytes': downloadedBytes,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<void> _setStatus(
          Database db, int sessionId, String status, int bytes) =>
      db.update(
        'local_report_cache',
        {
          'download_status': status,
          'downloaded_bytes': bytes,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'session_id = ?',
        whereArgs: [sessionId],
      );
}
