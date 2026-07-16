import 'package:sqflite/sqflite.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';

mixin MonitorBoardLocalRelayDaoMixin on DatabaseBase
    implements DatabaseTableHelper {
  Future<List<Map<String, dynamic>>> getMonitorBoardLocalRelayConfigs({
    String? userCode,
    String deviceScope = 'local',
  }) async {
    final db = await database;
    final userWhere = userCode == null || userCode.isEmpty
        ? "(userCode IS NULL OR userCode = '')"
        : 'userCode = ?';
    return await db.query(
      'MonitorBoardLocalRelayConfig',
      where: '$userWhere AND COALESCE(deviceScope, ?) = ?',
      whereArgs: [
        if (userCode != null && userCode.isNotEmpty) userCode,
        'local',
        deviceScope,
      ],
      orderBy: 'createdAt DESC',
    );
  }

  Future<int> upsertMonitorBoardLocalRelayConfig(
    Map<String, dynamic> config,
  ) async {
    return await insert('MonitorBoardLocalRelayConfig', config);
  }

  Future<int> deleteMonitorBoardLocalRelayConfig(String id) async {
    final db = await database;
    return await db.transaction((txn) async {
      await txn.delete(
        'MonitorBoardLocalRelayPacket',
        where: 'configId = ?',
        whereArgs: [id],
      );
      await txn.delete(
        'MonitorBoardLocalRelayReport',
        where: 'configId = ?',
        whereArgs: [id],
      );
      return await txn.delete(
        'MonitorBoardLocalRelayConfig',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<int> insertMonitorBoardLocalRelayPacket(
    Map<String, dynamic> packet,
  ) async {
    final databaseClient = await database;
    return await databaseClient.insert(
      'MonitorBoardLocalRelayPacket',
      packet,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<int> insertMonitorBoardLocalRelayPacketForRealtimeSync(
    Map<String, dynamic> packet,
  ) async {
    final db = await database;
    return await db.transaction((txn) async {
      final inserted = await txn.insert(
        'MonitorBoardLocalRelayPacket',
        packet,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final reportId = packet['reportId']?.toString().trim() ?? '';
      final syncStatus = packet['syncStatus']?.toString() ?? '';
      if (reportId.isNotEmpty && syncStatus == 'pending') {
        // 修改时间：2026-07-16  修改原因：蓝牙被动断开后，活动报告可能已经完成
        // 一轮同步并处于 synced；重连产生的新包虽然是 pending，但同步任务先按父报告
        // 状态查询，父报告不重新入队就永远看不到这些新包。包落库与报告重新入队必须
        // 放在同一事务，保证远程采集能够继续刷新且不会出现只有一半状态写入的窗口。
        await txn.update(
          'MonitorBoardLocalRelayReport',
          {'syncStatus': 'pending', 'lastError': null},
          where: 'id = ?',
          whereArgs: [reportId],
        );
      }
      return inserted;
    });
  }

  Future<int> requeueMonitorBoardLocalRelayReportForRealtimeSync(
    String reportId,
  ) async {
    final db = await database;
    return await db.update(
      'MonitorBoardLocalRelayReport',
      {'syncStatus': 'pending', 'lastError': null},
      where: 'id = ?',
      whereArgs: [reportId],
    );
  }

  Future<List<Map<String, dynamic>>> getMonitorBoardLocalRelayPackets(
    String configId, {
    int limit = 500,
    String? reportId,
  }) async {
    final db = await database;
    return await db.query(
      'MonitorBoardLocalRelayPacket',
      where:
          reportId == null ? 'configId = ?' : 'configId = ? AND reportId = ?',
      whereArgs: reportId == null ? [configId] : [configId, reportId],
      orderBy: 'measuredAt DESC',
      limit: limit,
    );
  }

  Future<List<String>> getPendingMonitorBoardLocalRelayPayloads(
    String configId,
  ) async {
    final db = await database;
    final rows = await db.query(
      'MonitorBoardLocalRelayPacket',
      columns: ['rawPayloadHex'],
      where: 'configId = ? AND syncStatus = ?',
      whereArgs: [configId, 'pending'],
      orderBy: 'measuredAt ASC',
    );
    return rows
        .map((row) => row['rawPayloadHex']?.toString() ?? '')
        .where((value) => value.isNotEmpty)
        .toList();
  }

  Future<List<Map<String, dynamic>>> getPendingMonitorBoardLocalRelayReports(
    String configId,
  ) async {
    final db = await database;
    return await db.query(
      'MonitorBoardLocalRelayReport',
      where: 'configId = ? AND syncStatus IN (?, ?)',
      whereArgs: [configId, 'pending', 'failed'],
      orderBy: 'createdAt ASC',
    );
  }

  Future<List<String>> getMonitorBoardLocalRelayReportPayloads(
    String reportId,
  ) async {
    final db = await database;
    final rows = await db.query(
      'MonitorBoardLocalRelayPacket',
      columns: ['rawPayloadHex'],
      where: 'reportId = ? AND syncStatus = ?',
      whereArgs: [reportId, 'pending'],
      orderBy: 'measuredAt ASC',
    );
    return rows
        .map((row) => row['rawPayloadHex']?.toString() ?? '')
        .where((value) => value.isNotEmpty)
        .toList();
  }

  Future<List<Map<String, dynamic>>>
      getPendingMonitorBoardLocalRelayReportPackets(
    String reportId,
  ) async {
    final db = await database;
    return await db.query(
      'MonitorBoardLocalRelayPacket',
      columns: ['id', 'rawPayloadHex', 'measuredAt'],
      where: 'reportId = ? AND syncStatus = ?',
      whereArgs: [reportId, 'pending'],
      orderBy: 'measuredAt ASC, id ASC',
    );
  }

  Future<int> insertMonitorBoardLocalRelayReport(
    Map<String, dynamic> report,
  ) async {
    final databaseClient = await database;
    return await databaseClient.insert(
      'MonitorBoardLocalRelayReport',
      report,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> getMonitorBoardLocalRelayReports(
    String configId,
  ) async {
    final db = await database;
    return await db.query(
      'MonitorBoardLocalRelayReport',
      where: 'configId = ?',
      whereArgs: [configId],
      orderBy: 'endedAt DESC',
    );
  }

  Future<int> markMonitorBoardLocalRelayReportSynced(String reportId) async {
    final db = await database;
    return await db.update(
      'MonitorBoardLocalRelayReport',
      {'syncStatus': 'synced', 'lastError': null},
      where: 'id = ?',
      whereArgs: [reportId],
    );
  }

  Future<int> markMonitorBoardLocalRelayReportLocal(String reportId) async {
    final db = await database;
    return await db.update(
      'MonitorBoardLocalRelayReport',
      {'syncStatus': 'local', 'lastError': null},
      where: 'id = ?',
      whereArgs: [reportId],
    );
  }

  Future<int> markMonitorBoardLocalRelayReportFailed(
    String reportId,
    String error,
  ) async {
    final db = await database;
    return await db.update(
      'MonitorBoardLocalRelayReport',
      {'syncStatus': 'failed', 'lastError': error},
      where: 'id = ?',
      whereArgs: [reportId],
    );
  }

  Future<int> markMonitorBoardLocalRelayReportPacketsStatus(
    String reportId,
    String status,
  ) async {
    final db = await database;
    return await db.update(
      'MonitorBoardLocalRelayPacket',
      {'syncStatus': status, 'lastError': null},
      where: 'reportId = ?',
      whereArgs: [reportId],
    );
  }

  Future<int> markMonitorBoardLocalRelayReportPacketIdsStatus(
    String reportId,
    List<String> packetIds,
    String status,
  ) async {
    if (packetIds.isEmpty) return 0;
    final db = await database;
    final placeholders = List.filled(packetIds.length, '?').join(',');
    return await db.update(
      'MonitorBoardLocalRelayPacket',
      {'syncStatus': status, 'lastError': null},
      where: 'reportId = ? AND id IN ($placeholders)',
      whereArgs: [reportId, ...packetIds],
    );
  }

  Future<int> enqueueLocalMonitorBoardLocalRelayReportsForSync(
    String configId,
  ) async {
    final db = await database;
    return await db.transaction((txn) async {
      final reports = await txn.query(
        'MonitorBoardLocalRelayReport',
        columns: ['id'],
        where: 'configId = ? AND syncStatus IN (?, ?)',
        whereArgs: [configId, 'local', 'failed'],
      );
      if (reports.isEmpty) return 0;
      final reportIds = reports
          .map((row) => row['id']?.toString() ?? '')
          .where((value) => value.isNotEmpty)
          .toList();
      if (reportIds.isEmpty) return 0;
      final placeholders = List.filled(reportIds.length, '?').join(',');
      await txn.update(
        'MonitorBoardLocalRelayReport',
        {'syncStatus': 'pending', 'lastError': null},
        where: 'id IN ($placeholders)',
        whereArgs: reportIds,
      );
      return await txn.rawUpdate(
        '''
        UPDATE MonitorBoardLocalRelayPacket
        SET syncStatus = 'pending',
            lastError = NULL
        WHERE reportId IN ($placeholders)
          AND syncStatus IN ('local', 'failed', 'draft', 'draft_pending', 'draft_local')
        ''',
        reportIds,
      );
    });
  }

  Future<int> markMonitorBoardLocalRelayReportPacketsForSync(
    String reportId,
  ) async {
    final db = await database;
    return await db.rawUpdate(
      '''
      UPDATE MonitorBoardLocalRelayPacket
      SET syncStatus = 'pending',
          lastError = NULL
      WHERE reportId = ?
        AND syncStatus IN ('draft_pending', 'draft_local', 'draft', 'local', 'failed')
      ''',
      [reportId],
    );
  }

  Future<int> assignMonitorBoardLocalRelayDraftPacketsToReport(
    String configId,
    String reportId,
  ) async {
    final db = await database;
    return await db.update(
      'MonitorBoardLocalRelayPacket',
      {'reportId': reportId},
      where:
          "configId = ? AND syncStatus IN (?, ?, ?) AND (reportId IS NULL OR reportId = '')",
      whereArgs: [configId, 'draft', 'draft_pending', 'draft_local'],
    );
  }

  Future<int> deleteMonitorBoardLocalRelayReport(String reportId) async {
    final db = await database;
    return await db.transaction((txn) async {
      await txn.delete(
        'MonitorBoardLocalRelayPacket',
        where: 'reportId = ?',
        whereArgs: [reportId],
      );
      return await txn.delete(
        'MonitorBoardLocalRelayReport',
        where: 'id = ?',
        whereArgs: [reportId],
      );
    });
  }

  Future<int> discardMonitorBoardLocalRelayMeasurement(
    String configId,
    String reportId,
  ) async {
    final db = await database;
    return await db.transaction((txn) async {
      final deletedPackets = await txn.delete(
        'MonitorBoardLocalRelayPacket',
        where: '''
          reportId = ?
          OR (
            configId = ?
            AND syncStatus IN (?, ?, ?)
            AND (reportId IS NULL OR reportId = '')
          )
        ''',
        whereArgs: [
          reportId,
          configId,
          'draft',
          'draft_pending',
          'draft_local',
        ],
      );
      await txn.delete(
        'MonitorBoardLocalRelayReport',
        where: 'id = ?',
        whereArgs: [reportId],
      );
      return deletedPackets;
    });
  }

  Future<int> markMonitorBoardLocalRelayPacketsSynced(
    String configId,
    List<String> payloads,
  ) async {
    if (payloads.isEmpty) return 0;
    final db = await database;
    final placeholders = List.filled(payloads.length, '?').join(',');
    return await db.update(
      'MonitorBoardLocalRelayPacket',
      {
        'syncStatus': 'synced',
        'lastError': null,
      },
      where: 'configId = ? AND rawPayloadHex IN ($placeholders)',
      whereArgs: [configId, ...payloads],
    );
  }

  Future<int> markMonitorBoardLocalRelayPacketsFailed(
    String configId,
    List<String> payloads,
    String error,
  ) async {
    if (payloads.isEmpty) return 0;
    final db = await database;
    final placeholders = List.filled(payloads.length, '?').join(',');
    return await db.rawUpdate(
      '''
      UPDATE MonitorBoardLocalRelayPacket
      SET syncStatus = 'pending',
          retryCount = retryCount + 1,
          lastError = ?
      WHERE configId = ? AND rawPayloadHex IN ($placeholders)
      ''',
      [error, configId, ...payloads],
    );
  }
}
