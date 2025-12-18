import 'package:flutter/widgets.dart';
import 'package:solutionltcontrol/core/utils/error_handler.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';
import 'package:solutionltcontrol/data/entity/root_sync_entity.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Base class for database initialization and management
class DatabaseBase {
  @protected
  Future<DateTime?> syncDataBaseFromServer<T extends BaseSyncEntity>({
    required Database database,
    required String tableName,
    required List<T> records,
  }) async {
    return await ErrorHandler.safeExecute<DateTime?>(
      operation: () async {
        if (records.isEmpty) return null;

        final db = database;

        final hasSyncStatus = records.first is RootSyncEntity;

        // 1. 先批量查询所有记录的存在状态
        final uids = records.map((r) => r.uid).toList();
        final placeholders = List.filled(uids.length, '?').join(',');
        final existingRecords = await db.query(
          tableName,
          columns: ['uid'],
          where: 'uid IN ($placeholders)',
          whereArgs: uids,
        );

        // 2. 创建存在状态映射
        final existingUids = <String>{};
        for (var record in existingRecords) {
          existingUids.add(record['uid'] as String);
        }

        Log.i(
            '[$tableName] 批量查询完成: 现有 ${existingUids.length} 条，待同步 ${records.length} 条');

        try {
          // 3. 尝试事务批量插入/更新
          await db.transaction((txn) async {
            for (var record in records) {
              final uid = record.uid;
              final recordMap = record.toMap(true);
              final isExisting = existingUids.contains(uid);

              // 3. 只对有 syncStatus 字段的表设置该值
              final dataToSave =
                  hasSyncStatus ? {...recordMap, 'syncStatus': 1} : recordMap;

              if (isExisting) {
                // 更新现有记录
                await txn.update(
                  tableName,
                  dataToSave,
                  where: 'uid = ?',
                  whereArgs: [uid],
                );
              } else {
                // 插入新记录
                await txn.insert(
                  tableName,
                  dataToSave,
                );
              }
            }
          });

          // 事务成功，返回最后一条记录的时间
          Log.i('[$tableName] 事务同步成功: ${records.length} 条记录');
          return records.last.serverUpdateTime;
        } catch (e, stackTrace) {
          Log.e('[$tableName] 事务同步失败，开始逐条同步', error: e, stackTrace: stackTrace);
        }

        // 4. 事务失败，逐条插入（重新查询每条记录的状态）
        DateTime? lastSuccessTime;
        int successCount = 0;

        for (var record in records) {
          try {
            final uid = record.uid;
            final recordMap = record.toMap(true);

            // 重新检查单条记录是否存在（因为事务失败后状态可能已变）
            final existing = await db.query(
              tableName,
              where: 'uid = ?',
              whereArgs: [uid],
            );

            int result;
            if (existing.isNotEmpty) {
              // 更新现有记录
              result = await db.update(
                tableName,
                {...recordMap, 'syncStatus': 1},
                where: 'uid = ?',
                whereArgs: [uid],
              );
            } else {
              // 插入新记录
              result = await db.insert(
                tableName,
                {...recordMap, 'syncStatus': 1},
              );
            }

            if (result > 0) {
              successCount++;
              lastSuccessTime = record.serverUpdateTime;
            } else {
              Log.w('[$tableName] 同步失败: $uid');
              break; // 遇到失败就停止，保证返回连续成功的最后时间
            }
          } catch (e, stackTrace) {
            Log.e(
              '[$tableName] 同步记录失败: ${record.uid}',
              error: e,
              stackTrace: stackTrace,
            );
            break; // 遇到异常就停止
          }
        }

        Log.i('[$tableName] 逐条同步完成: $successCount/${records.length} 条成功');
        return lastSuccessTime;
      },
      operationName: 'syncDataBaseFromServer($tableName)',
      defaultValue: null,
    );
  }
}
