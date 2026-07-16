import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:solutionltcontrol/data/entity/sync_version_entity.dart';
import 'package:solutionltcontrol/services/database/daos/data_collection_dao.dart';
import 'package:solutionltcontrol/services/database/daos/data_deleted_record_dao.dart';
import 'package:solutionltcontrol/services/database/daos/data_inspection_dao.dart';
import 'package:solutionltcontrol/services/database/daos/database_common_dao.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:solutionltcontrol/services/database/daos/monitor_board_local_relay_dao.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';
import 'package:solutionltcontrol/services/database/daos/raw_data_collection_dao.dart';
import 'package:solutionltcontrol/services/database/daos/sync_log_dao.dart';
import 'package:solutionltcontrol/services/database/daos/sync_version_dao.dart';
import 'package:solutionltcontrol/services/database/daos/server_report_cache_dao.dart';
import 'package:sqflite/sqflite.dart';
import 'daos/database_base.dart';
//1. 我们查询采集或者巡检的record记录的时候，会传入userCode参数，用来做不同用户的数据管理
//(1) 如果userCode为空，则查询记录中userCode为空的所有记录
//(2) 如果userCode不为空，则查询记录中userCode等于传入值的所有记录，并且加上userCode is null的记录

//2. 我们的数据要与服务器做同步，上传和下载（用户无感）
//(1) 上传： 当用户创建采集或者巡检记录（用户点击了完成巡检的才上传）的时候，我们会将数据上传到服务器
//(2) 下载： 当用户登录的时候，我们会从服务器下载最新的数据到本地数据库
//(3) 数据冲突处理： 服务器数据优先，下载的数据覆盖本地数据
//(4) 要考虑我们的软件有时候没有网络所以导致没有做数据同步，所以我们要在用户登录成功后，做数据同步操作
//(5) 要考虑我们的数据在本地删除或者服务器做了删除操作，都要处理相关的可能性

//3. 我们的采集数据是可能用户没有登陆的，即userCode为空的时候
//(1) 当我们用户登陆的时候，会执行一个操作，将当前userCode为空的记录，全部改为当前登陆用户的userCode

//4. 希望优化当前类
//(1) 封装有些相同的查询条件，避免重复代码。譬如createDateTime范围查询，userCode查询等

/// 数据库操作类 - 优化版本
///
/// 优化要点：
/// 1. 修复 userCode 查询逻辑
/// 2. 封装通用查询条件构建器
/// 3. 添加数据同步相关方法
/// 4. 添加用户登录时的数据归属转移
/// 5. 优化代码复用性
class AppDatabase extends DatabaseBase
    with
        QueryBuilderMixin,
        DatabaseCommonDaoMixin,
        DataCollectionDaoMixin,
        RawDataCollectionDaoMixin,
        DataInspectionDaoMixin,
        DataDeletedRecordDaoMixin,
        SyncLogDaoMixin,
        SyncVersionDaoMixin,
        MonitorBoardLocalRelayDaoMixin,
        ServerReportCacheDaoMixin,
        DatabaseTableHelper {
  /// 修改：统一处理所有类型的删除记录
  Future<void> syncDeletedRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;
    await syncDeletedCollectionRecords(deletedUids);
    await syncDeletedInspectionRecords(deletedUids);
    await syncDeletedRawCollectionRecords(deletedUids);
  }

  // 修改时间：2026-06-04  修改原因：账号删除后清理本地该账号关联的业务数据，避免残留数据影响合规与切换账号体验
  /// 清除指定用户的全部本地业务数据（采集记录、巡检记录、同步日志等）。
  Future<void> purgeUserData(String userCode) async {
    if (userCode.trim().isEmpty) return;

    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'ServerReportCache',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );
      // 清理 DataCollectionRecord 及其关联的 DataCollectionPacket
      final collectionRecords = await txn.query(
        'DataCollectionRecord',
        columns: ['uid'],
        where: 'userCode = ?',
        whereArgs: [userCode],
      );
      final collectionUids = collectionRecords
          .map((e) => e['uid']?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      if (collectionUids.isNotEmpty) {
        final placeholders = List.filled(collectionUids.length, '?').join(',');
        await txn.delete(
          'DataCollectionPacket',
          where: 'dataCollectionRecordUId IN ($placeholders)',
          whereArgs: collectionUids,
        );
      }
      await txn.delete(
        'DataCollectionRecord',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );

      // 清理 RawDataCollectionRecord 及其关联的 RawDataCollectionPacket
      final rawRecords = await txn.query(
        'RawDataCollectionRecord',
        columns: ['uid'],
        where: 'userCode = ?',
        whereArgs: [userCode],
      );
      final rawUids = rawRecords
          .map((e) => e['uid']?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      if (rawUids.isNotEmpty) {
        final placeholders = List.filled(rawUids.length, '?').join(',');
        await txn.delete(
          'RawDataCollectionPacket',
          where: 'rawDataCollectionRecordUId IN ($placeholders)',
          whereArgs: rawUids,
        );
      }
      await txn.delete(
        'RawDataCollectionRecord',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );

      // 清理 DataInspectionRecord 及其关联的 DataInspectionPoint / DataInspectionPacket
      final inspectionRecords = await txn.query(
        'DataInspectionRecord',
        columns: ['uid'],
        where: 'userCode = ?',
        whereArgs: [userCode],
      );
      final inspectionUids = inspectionRecords
          .map((e) => e['uid']?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      if (inspectionUids.isNotEmpty) {
        final recordPlaceholders =
            List.filled(inspectionUids.length, '?').join(',');
        final points = await txn.query(
          'DataInspectionPoint',
          columns: ['uid'],
          where: 'dataInspectionRecordUId IN ($recordPlaceholders)',
          whereArgs: inspectionUids,
        );
        final pointUids = points
            .map((e) => e['uid']?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toList();
        if (pointUids.isNotEmpty) {
          final pointPlaceholders =
              List.filled(pointUids.length, '?').join(',');
          await txn.delete(
            'DataInspectionPacket',
            where: 'dataInspectionPointUId IN ($pointPlaceholders)',
            whereArgs: pointUids,
          );
        }
        await txn.delete(
          'DataInspectionPoint',
          where: 'dataInspectionRecordUId IN ($recordPlaceholders)',
          whereArgs: inspectionUids,
        );
      }
      await txn.delete(
        'DataInspectionRecord',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );

      await txn.delete(
        'DataDeletedRecord',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );
      await txn.delete(
        'SyncVersion',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );
      await txn.delete(
        'SyncLog',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );

      // 修改时间：2026-07-11  修改原因：本地采集报告的报告表和数据包表
      // 没有 userCode，必须先通过当前用户的配置 id 级联删除子数据，
      // 再删除配置；子查询严格使用 userCode = ?，不会波及其他账号或匿名数据。
      await txn.rawDelete(
        '''
        DELETE FROM MonitorBoardLocalRelayPacket
        WHERE configId IN (
          SELECT id FROM MonitorBoardLocalRelayConfig WHERE userCode = ?
        )
        ''',
        [userCode],
      );
      await txn.rawDelete(
        '''
        DELETE FROM MonitorBoardLocalRelayReport
        WHERE configId IN (
          SELECT id FROM MonitorBoardLocalRelayConfig WHERE userCode = ?
        )
        ''',
        [userCode],
      );
      await txn.delete(
        'MonitorBoardLocalRelayConfig',
        where: 'userCode = ?',
        whereArgs: [userCode],
      );
    });
  }

  /// 清理旧的同步日志
  Future<int> clearOldSyncLogs({int days = 30}) async {
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    return await delete(
      'SyncLog',
      where: 'syncTime < ?',
      whereArgs: [cutoffDate.toIso8601String()],
    );
  }

  /// 获取同步统计信息
  Future<Map<String, dynamic>> getSyncStats({String? userCode}) async {
    final db = await database;
    Map<String, dynamic> stats = {};

    // 上传统计
    final uploadResult = await db.rawQuery('''
      SELECT COUNT(*) as count, SUM(recordCount) as total
      FROM SyncLog 
      WHERE syncType = 'Upload' AND status = 'Success'
      ${userCode != null ? "AND userCode = ?" : ""}
    ''', userCode != null ? [userCode] : null);

    stats['upload_count'] = Sqflite.firstIntValue(uploadResult) ?? 0;
    stats['upload_records'] = uploadResult.first['total'] ?? 0;

    // 下载统计
    final downloadResult = await db.rawQuery('''
      SELECT COUNT(*) as count, SUM(recordCount) as total
      FROM SyncLog 
      WHERE syncType = 'Download' AND status = 'Success'
      ${userCode != null ? "AND userCode = ?" : ""}
    ''', userCode != null ? [userCode] : null);

    stats['download_count'] = Sqflite.firstIntValue(downloadResult) ?? 0;
    stats['download_records'] = downloadResult.first['total'] ?? 0;

    // 失败统计
    final failedResult = await db.rawQuery('''
      SELECT COUNT(*) as count
      FROM SyncLog 
      WHERE status = 'Failed'
      ${userCode != null ? "AND userCode = ?" : ""}
    ''', userCode != null ? [userCode] : null);

    stats['failed_count'] = Sqflite.firstIntValue(failedResult) ?? 0;

    // 最后同步时间
    final lastSyncResult = await db.query(
      'SyncLog',
      where: userCode != null ? 'userCode = ?' : null,
      whereArgs: userCode != null ? [userCode] : null,
      orderBy: 'syncTime DESC',
      limit: 1,
    );

    if (lastSyncResult.isNotEmpty) {
      stats['last_sync_time'] = lastSyncResult.first['syncTime'];
    }

    return stats;
  }

  /// 清理已标记删除的数据（硬删除）
  Future<Map<String, int>> cleanDeletedData() async {
    final db = await database;
    Map<String, int> result = {};

    final collectionRecords = await db.query(
      'DataCollectionRecord',
      columns: ['uid'],
      where: 'isDeleted = 1',
    );

    if (collectionRecords.isNotEmpty) {
      final uids = collectionRecords.map((r) => r['uid']).toList();
      final placeholders = List.filled(uids.length, '?').join(',');
      await db.delete(
        'DataCollectionPacket',
        where: 'dataCollectionRecordUId IN ($placeholders)',
        whereArgs: uids,
      );
    }
// 新增：清理 RawDataCollection
    final rawCollectionRecords = await db.query(
      'RawDataCollectionRecord',
      columns: ['uid'],
      where: 'isDeleted = 1',
    );
    if (rawCollectionRecords.isNotEmpty) {
      final uids = rawCollectionRecords.map((r) => r['uid']).toList();
      final placeholders = List.filled(uids.length, '?').join(',');
      await db.delete(
        'RawDataCollectionPacket',
        where: 'rawDataCollectionRecordUId IN ($placeholders)',
        whereArgs: uids,
      );
    }
    result['RawDataCollectionRecord'] = await db.delete(
      'RawDataCollectionRecord',
      where: 'isDeleted = 1',
    );
    result['DataCollectionPacket'] = await db.delete(
      'DataCollectionPacket',
      where: 'isDeleted = 1',
    );

    result['DataCollectionRecord'] = await db.delete(
      'DataCollectionRecord',
      where: 'isDeleted = 1',
    );

    final inspectionRecords = await db.query(
      'DataInspectionRecord',
      columns: ['uid'],
      where: 'isDeleted = 1',
    );

    if (inspectionRecords.isNotEmpty) {
      final recordUids = inspectionRecords.map((r) => r['uid']).toList();
      final recordPlaceholders = List.filled(recordUids.length, '?').join(',');

      final points = await db.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId IN ($recordPlaceholders)',
        whereArgs: recordUids,
      );

      if (points.isNotEmpty) {
        final pointUids = points.map((p) => p['uid']).toList();
        final pointPlaceholders = List.filled(pointUids.length, '?').join(',');
        await db.delete(
          'DataInspectionPacket',
          where: 'dataInspectionPointUId IN ($pointPlaceholders)',
          whereArgs: pointUids,
        );
      }

      await db.delete(
        'DataInspectionPoint',
        where: 'dataInspectionRecordUId IN ($recordPlaceholders)',
        whereArgs: recordUids,
      );
    }

    result['DataInspectionRecord'] = await db.delete(
      'DataInspectionRecord',
      where: 'isDeleted = 1',
    );

    return result;
  }

  /// 获取数据库统计信息
  Future<Map<String, dynamic>> getDatabaseStats() async {
    final db = await database;
    Map<String, dynamic> stats = {};

    final tables = [
      'DataCollectionRecord',
      'DataCollectionPacket',
      'RawDataCollectionRecord', // 新增
      'RawDataCollectionPacket', // 新增
      'DataInspectionRecord',
      'DataInspectionPoint',
      'DataInspectionPacket',
      'DataDeletedRecord', // 删除记录表
    ];

    for (var table in tables) {
      final result = await db.rawQuery('SELECT COUNT(*) as count FROM $table');
      stats['${table}_total'] = Sqflite.firstIntValue(result) ?? 0;

      final deletedResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM $table WHERE isDeleted = 1',
      );
      stats['${table}_deleted'] = Sqflite.firstIntValue(deletedResult) ?? 0;
    }

    try {
      Directory documentsDirectory = await getApplicationDocumentsDirectory();
      String path = join(documentsDirectory.path, dbName);
      final file = File(path);
      if (await file.exists()) {
        stats['database_size_bytes'] = await file.length();
        stats['database_size_mb'] = (await file.length()) / (1024 * 1024);
      }
    } catch (e) {
      debugPrint('获取数据库大小失败: $e');
    }

    return stats;
  }

  /// 获取同步摘要（每个表的同步情况）
  Future<List<SyncSummary>> getSyncSummary(String? userCode) async {
    final db = await database;
    final summaries = <SyncSummary>[];

    // 定义需要统计的表
    final tables = [
      'DataCollectionRecord',
      'RawDataCollectionRecord',
      'DataInspectionRecord',
    ];

    for (final tableName in tables) {
      try {
        // 1. 获取总记录数
        final userCondition = buildUserCodeCondition(userCode);
        final deleteCondition = buildisDeletedCondition();
        final combined = combineConditions([userCondition, deleteCondition]);

        final totalResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM $tableName WHERE ${combined.where}',
          combined.args,
        );
        final totalCount = totalResult.first['count'] as int? ?? 0;

        // 2. 获取未同步记录数
        final unsyncedCondition = combineConditions([
          userCondition,
          deleteCondition,
          QueryCondition(where: 'syncStatus = 0', args: []),
        ]);

        final unsyncedResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM $tableName WHERE ${unsyncedCondition.where}',
          unsyncedCondition.args,
        );
        final newCount = unsyncedResult.first['count'] as int? ?? 0;

        // 3. 获取最后同步时间
        DateTime? lastSyncTime;
        try {
          final syncTimeResult = await db.query(
            'SyncVersion',
            columns: ['lastSyncTime'],
            where: 'tableName = ? AND userCode = ?',
            whereArgs: [tableName, userCode ?? ''],
            orderBy: 'lastSyncTime DESC',
            limit: 1,
          );

          if (syncTimeResult.isNotEmpty) {
            final timeStr = syncTimeResult.first['lastSyncTime'] as String?;
            if (timeStr != null) {
              lastSyncTime = DateTime.parse(timeStr);
            }
          }
        } catch (e) {
          debugPrint('[AppDatabase] 获取 $tableName 最后同步时间失败: $e');
        }

        // 4. 创建摘要对象
        summaries.add(SyncSummary(
          tableName: tableName,
          totalCount: totalCount,
          newCount: newCount,
          updatedCount: totalCount - newCount,
          deletedCount: 0,
          lastSyncTime: lastSyncTime,
        ));

        debugPrint(
          '[AppDatabase] $tableName 摘要: 总计=$totalCount, 未同步=$newCount, 最后同步=${lastSyncTime ?? "从未"}',
        );
      } catch (e) {
        debugPrint('[AppDatabase] 获取 $tableName 摘要失败: $e');
        // 发生错误时添加空摘要
        summaries.add(SyncSummary(
          tableName: tableName,
          totalCount: 0,
          newCount: 0,
          updatedCount: 0,
          deletedCount: 0,
          lastSyncTime: null,
        ));
      }
    }

    return summaries;
  }

  /// 获取未同步记录数量（用于决定同步策略）
  Future<int> getUnsyncedRecordCount(String tableName) async {
    final db = await database;

    try {
      final result = await db.rawQuery(
        'SELECT COUNT(*) as count FROM $tableName WHERE syncStatus = 0 AND (isDeleted IS NULL OR isDeleted = 0)',
      );

      return result.first['count'] as int? ?? 0;
    } catch (e) {
      debugPrint('[AppDatabase] 获取 $tableName 未同步记录数失败: $e');
      return 0;
    }
  }
  // ==================== 同步版本管理 ====================

  /// 获取表的最后同步时间
  /// 更新表的同步时间

  /// 获取所有同步版本信息
  Future<List<SyncVersionEntity>> getAllSyncVersions() async {
    final maps = await query('SyncVersion', orderBy: 'updateTime DESC');
    return maps.map((map) => SyncVersionEntity.fromMap(map)).toList();
  }

  /// 执行数据库优化（VACUUM）
  Future<void> vacuumDatabase() async {
    final db = await database;
    await db.execute('VACUUM');
  }
}
