import 'package:sqflite/sqflite.dart';

import 'database_base.dart';
import 'database_table_helper.dart';

mixin ServerReportCacheDaoMixin on DatabaseBase implements DatabaseTableHelper {
  Future<List<Map<String, dynamic>>> getServerReportCache({
    required String userCode,
    required String category,
  }) async {
    final db = await database;
    return db.query(
      'ServerReportCache',
      where: 'userCode = ? AND category = ?',
      whereArgs: [userCode, category],
      orderBy: 'reportTime DESC, cachedAt DESC',
    );
  }

  Future<Map<String, dynamic>?> getServerReportCacheItem({
    required String userCode,
    required String category,
    required String serverId,
  }) async {
    final db = await database;
    final rows = await db.query(
      'ServerReportCache',
      where: 'userCode = ? AND category = ? AND serverId = ?',
      whereArgs: [userCode, category, serverId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> deleteServerReportCacheItems({
    required String userCode,
    required String category,
    required List<String> serverIds,
  }) async {
    if (serverIds.isEmpty) return 0;
    final db = await database;
    final placeholders = List.filled(serverIds.length, '?').join(',');
    return db.delete(
      'ServerReportCache',
      where: 'userCode = ? AND category = ? AND serverId IN ($placeholders)',
      whereArgs: [userCode, category, ...serverIds],
    );
  }

  /// 用服务器当前快照替换某一分类；服务器已删除的报告会从缓存同步移除。
  Future<void> replaceServerReportCategoryCache({
    required String userCode,
    required String category,
    required List<Map<String, dynamic>> rows,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final serverIds = rows
          .map((row) => row['serverId']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      if (serverIds.isEmpty) {
        await txn.delete(
          'ServerReportCache',
          where: 'userCode = ? AND category = ?',
          whereArgs: [userCode, category],
        );
      } else {
        final placeholders = List.filled(serverIds.length, '?').join(',');
        await txn.delete(
          'ServerReportCache',
          where:
              'userCode = ? AND category = ? AND serverId NOT IN ($placeholders)',
          whereArgs: [userCode, category, ...serverIds],
        );
      }
      for (final row in rows) {
        await txn.insert(
          'ServerReportCache',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<int> deleteServerReportCacheForUser(String userCode) async {
    final db = await database;
    return db.delete(
      'ServerReportCache',
      where: 'userCode = ?',
      whereArgs: [userCode],
    );
  }
}
