import 'package:solutionltcontrol/data/entity/sync_version_entity.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';
import 'package:uuid/uuid.dart';

mixin SyncVersionDaoMixin on DatabaseBase
    implements QueryBuilderMixin, DatabaseTableHelper {
  /// 获取最后同步时间
  Future<DateTime?> getLastSyncTime(
      String userCode, String tableName, String syncType) async {
    final maps = await query(
      'SyncVersion',
      where: 'userCode = ? AND tableName = ?  AND syncType = ? ',
      whereArgs: [userCode, tableName, syncType],
      orderBy: 'lastSyncTime DESC',
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return DateTime.parse(maps.first['lastSyncTime'] as String);
    }
    return null;
  }

  /// 获取最新的同步时间（所有表中最新的一条记录）
  Future<DateTime?> getLatestSyncTime(String userCode) async {
    final maps = await query(
      'SyncVersion',
      where: 'userCode = ?',
      whereArgs: [userCode],
      orderBy: 'updateDateTime DESC',
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return DateTime.parse(maps.first['updateDateTime'] as String);
    }
    return null;
  }

  Future<void> updateSyncVersion({
    required String tableName,
    required String syncType,
    required DateTime syncTime,
    required String userCode,
  }) async {
    final existing = await query(
      'SyncVersion',
      where: 'tableName = ? AND syncType = ? AND userCode = ?',
      whereArgs: [tableName, syncType, userCode],
    );

    final entity = SyncVersionEntity(
        uid: existing.isNotEmpty
            ? existing.first['uid'] as String
            : const Uuid().v4(),
        tableName: tableName,
        syncType: syncType,
        lastSyncTime: syncTime,
        userCode: userCode);

    if (existing.isEmpty) {
      await insert('SyncVersion', entity.toMap(true));
    } else {
      await update(
        'SyncVersion',
        entity.toMap(true),
        where: 'uid = ?',
        whereArgs: [entity.uid],
      );
    }
  }
}
