import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';
import 'package:sqflite/sqflite.dart';

mixin SyncLogDaoMixin on DatabaseBase
    implements QueryBuilderMixin, DatabaseTableHelper {
  /// 查询同步日志
  Future<List<SyncLogEntity>> querySyncLogs({
    DateTime? startTime,
    DateTime? endTime,
    String? syncType,
    String? tableName,
    String? userCode,
    int page = 0,
    int pageSize = 20,
  }) async {
    List<String> conditions = [];
    List<dynamic> args = [];

    if (startTime != null) {
      conditions.add('syncTime >= ?');
      args.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      conditions.add('syncTime <= ?');
      args.add(endTime.toIso8601String());
    }

    if (syncType != null && syncType.isNotEmpty) {
      conditions.add('syncType = ?');
      args.add(syncType);
    }

    if (tableName != null && tableName.isNotEmpty) {
      conditions.add('tableName = ?');
      args.add(tableName);
    }

    if (userCode != null && userCode.isNotEmpty) {
      conditions.add('userCode = ?');
      args.add(userCode);
    }

    final where = conditions.isNotEmpty ? conditions.join(' AND ') : null;
    final offset = page * pageSize;

    final maps = await query(
      'SyncLog',
      where: where,
      whereArgs: args.isNotEmpty ? args : null,
      orderBy: 'syncTime DESC',
      limit: pageSize,
      offset: offset,
    );

    return maps.map((map) => SyncLogEntity.fromMap(map)).toList();
  }

  /// 获取同步日志总数
  Future<int> getSyncLogsCount({
    DateTime? startTime,
    DateTime? endTime,
    String? syncType,
    String? tableName,
    String? userCode,
  }) async {
    List<String> conditions = [];
    List<dynamic> args = [];

    if (startTime != null) {
      conditions.add('syncTime >= ?');
      args.add(startTime.toIso8601String());
    }

    if (endTime != null) {
      conditions.add('syncTime <= ?');
      args.add(endTime.toIso8601String());
    }

    if (syncType != null && syncType.isNotEmpty) {
      conditions.add('syncType = ?');
      args.add(syncType);
    }

    if (tableName != null && tableName.isNotEmpty) {
      conditions.add('tableName = ?');
      args.add(tableName);
    }

    if (userCode != null && userCode.isNotEmpty) {
      conditions.add('userCode = ?');
      args.add(userCode);
    }

    final where = conditions.isNotEmpty ? conditions.join(' AND ') : null;
    final whereClause = where ?? '1=1';

    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM SyncLog WHERE $whereClause',
      args.isNotEmpty ? args : null,
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  // 添加同步日志相关方法
  /// 插入同步日志
  Future<int> insertSyncLog(SyncLogEntity entity) async {
    return await insert('SyncLog', entity.toMap(true));
  }
}
