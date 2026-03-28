import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/entity/data_deleted_record_entity.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';
import 'package:uuid/uuid.dart';

/// 删除记录数据访问对象
mixin DataDeletedRecordDaoMixin on DatabaseBase
    implements QueryBuilderMixin, DatabaseTableHelper {
  /// 插入删除记录
  Future<void> insertDeletedRecord({
    required String recordUid,
    required String tableName,
    required String? userCode,
  }) async {
    final entity = DataDeletedRecordEntity(
      uid: const Uuid().v4(),
      recordUid: recordUid,
      tableName: tableName,
      userCode: userCode,
      syncStatus: 0, // 未同步
      createDateTime: DateTime.now(),
      updateDateTime: DateTime.now(),
      isDeleted: 0,
      version: 1,
    );

    await insert('DataDeletedRecord', entity.toMap(true));
  }

  /// 批量插入删除记录
  Future<void> batchInsertDeletedRecords({
    required List<String> recordUids,
    required String tableName,
    required String? userCode,
  }) async {
    if (recordUids.isEmpty) return;

    final db = await database;
    final batch = db.batch();

    for (final recordUid in recordUids) {
      final entity = DataDeletedRecordEntity(
        uid: const Uuid().v4(),
        recordUid: recordUid,
        tableName: tableName,
        userCode: userCode,
        syncStatus: 0,
        createDateTime: DateTime.now(),
        updateDateTime: DateTime.now(),
        isDeleted: 0,
        version: 1,
      );

      batch.insert('DataDeletedRecord', entity.toMap(true));
    }

    await batch.commit(noResult: true);
  }

  /// 获取未同步的删除记录（分页）
  Future<List<DataDeletedRecordEntity>> getUnsyncedDeletedRecordsPaged(
    String? userCode, {
    required int page,
    required int pageSize,
    List<String> excludeUids = const [],
  }) async {
    if (userCode == null || userCode == "") {
      return [];
    }

    final db = await database;
    final offset = page * pageSize;

    // 构建查询条件
    String whereClause =
        'syncStatus = 0 AND (userCode = ? OR userCode IS NULL)';
    List<dynamic> whereArgs = [userCode];

    // 修改时间：2026-03-28  修改原因：排除条件改用recordUid字段，与服务器返回的失败ID（即目标记录UID）保持一致
    // 排除失败多次的记录
    if (excludeUids.isNotEmpty) {
      final placeholders = List.filled(excludeUids.length, '?').join(',');
      whereClause = '$whereClause AND recordUid NOT IN ($placeholders)';
      whereArgs.addAll(excludeUids);
    }

    final maps = await db.query(
      'DataDeletedRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'createDateTime ASC',
      limit: pageSize,
      offset: offset,
    );

    return maps.map((map) => DataDeletedRecordEntity.fromMap(map)).toList();
  }

  /// 批量标记删除记录为已同步
  Future<int> batchMarkDeletedRecordsAsSynced(List<String> uids) async {
    if (uids.isEmpty) return 0;

    final db = await database;
    final batch = db.batch();

    for (final uid in uids) {
      batch.update(
        'DataDeletedRecord',
        {
          'syncStatus': 1,
          'updateDateTime': DateTime.now().toIso8601String(),
        },
        //服务器返回的是recordUid，不是该对象的uId
        where: 'recordUid = ?',
        whereArgs: [uid],
      );
    }

    final results = await batch.commit();
    return results.length;
  }

  /// 从服务器同步删除记录（应用删除操作）
  Future<void> applyServerDeletions(
      List<DataDeletedRecordEntity> deletions) async {
    if (deletions.isEmpty) return;

    final db = await database;

    // 按表名分组
    final Map<String, List<String>> deletionsByTable = {};
    for (final deletion in deletions) {
      if (deletion.recordUid == null || deletion.tableName == null) continue;

      deletionsByTable.putIfAbsent(deletion.tableName!, () => []);
      deletionsByTable[deletion.tableName!]!.add(deletion.recordUid!);
    }

    // 按表批量删除
    for (final entry in deletionsByTable.entries) {
      final tableName = entry.key;
      final recordUids = entry.value;

      if (recordUids.isEmpty) continue;

      try {
        final placeholders = List.filled(recordUids.length, '?').join(',');
        await db.delete(
          tableName,
          where: 'uid IN ($placeholders)',
          whereArgs: recordUids,
        );
        debugPrint(
            '[DataDeletedRecordDao] 批量删除 $tableName: ${recordUids.length} 条');
      } catch (e) {
        debugPrint('[DataDeletedRecordDao] 批量删除失败 $tableName - $e');
      }
    }
  }

  /// 清理已同步的删除记录（可选，定期清理）
  Future<int> cleanSyncedDeletedRecords({int daysToKeep = 30}) async {
    final cutoffDate = DateTime.now().subtract(Duration(days: daysToKeep));

    return await delete(
      'DataDeletedRecord',
      where: 'syncStatus = 1 AND updateDateTime < ?',
      whereArgs: [cutoffDate.toIso8601String()],
    );
  }

  /// 获取删除记录统计
  Future<Map<String, int>> getDeletedRecordStats(String? userCode) async {
    final db = await database;
    final result = <String, int>{};

    // 未同步的删除记录数
    final unsyncedResult = await db.rawQuery('''
      SELECT COUNT(*) as count 
      FROM DataDeletedRecord 
      WHERE syncStatus = 0 AND (userCode = ? OR userCode IS NULL)
    ''', [userCode ?? '']);
    result['unsynced'] = unsyncedResult.first['count'] as int? ?? 0;

    // 已同步的删除记录数
    final syncedResult = await db.rawQuery('''
      SELECT COUNT(*) as count 
      FROM DataDeletedRecord 
      WHERE syncStatus = 1 AND (userCode = ? OR userCode IS NULL)
    ''', [userCode ?? '']);
    result['synced'] = syncedResult.first['count'] as int? ?? 0;

    // 按表统计
    final tableStatsResult = await db.rawQuery('''
      SELECT tableName, COUNT(*) as count 
      FROM DataDeletedRecord 
      WHERE userCode = ? OR userCode IS NULL
      GROUP BY tableName
    ''', [userCode ?? '']);

    for (final row in tableStatsResult) {
      final tableName = row['tableName'] as String?;
      final count = row['count'] as int? ?? 0;
      if (tableName != null) {
        result['table_$tableName'] = count;
      }
    }

    return result;
  }
}
