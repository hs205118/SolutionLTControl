import 'package:sqflite/sqflite.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';

mixin MonitorBoardLocalRelayDaoMixin on DatabaseBase
    implements DatabaseTableHelper {
  Future<List<Map<String, dynamic>>> getMonitorBoardLocalRelayConfigs() async {
    final db = await database;
    return await db.query(
      'MonitorBoardLocalRelayConfig',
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

  Future<List<Map<String, dynamic>>> getMonitorBoardLocalRelayPackets(
    String configId, {
    int limit = 500,
  }) async {
    final db = await database;
    return await db.query(
      'MonitorBoardLocalRelayPacket',
      where: 'configId = ?',
      whereArgs: [configId],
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
