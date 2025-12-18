import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';

mixin DatabaseCommonDaoMixin on DatabaseBase
    implements QueryBuilderMixin, DatabaseTableHelper {
  /// 新增：批量将记录标记为已同步（通常用于删除操作后）
  Future<void> markRecordsAsSynced(List<String> uids) async {
    if (uids.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    final now = DateTime.now().toIso8601String();
    final tables = [
      'DataCollectionRecord',
      'DataInspectionRecord',
      'RawDataCollectionRecord'
    ];

    // 使用IN子句一次性更新多条记录
    final placeholders = List.filled(uids.length, '?').join(',');
    for (var table in tables) {
      batch.update(
        table,
        {'syncStatus': 1, 'updateDateTime': now},
        where: 'uid IN ($placeholders)',
        whereArgs: uids,
      );
    }
    await batch.commit(noResult: true);
  }

  /// 新增：获取所有需要同步的、被标记为删除的记录UID
  Future<List<String>> getUnsyncedDeletedRecordUids(String? userCode) async {
    final db = await database;
    final List<String> uids = [];
    final tables = [
      'DataCollectionRecord',
      'DataInspectionRecord',
      'RawDataCollectionRecord'
    ];

    for (var table in tables) {
      final userCondition = buildUserCodeCondition(userCode);
      final combined = combineConditions([
        userCondition,
        QueryCondition(where: 'isDeleted = 1 AND syncStatus = 0', args: []),
      ]);
      final results = await db.query(table,
          columns: ['uid'], where: combined.where, whereArgs: combined.args);
      uids.addAll(results.map((map) => map['uid'] as String));
    }
    return uids;
  }
}
