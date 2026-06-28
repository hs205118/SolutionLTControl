import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';
import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_collection_record_entity.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'database_base.dart';
import 'query_helper.dart';

mixin DataCollectionDaoMixin on DatabaseBase
    implements QueryBuilderMixin, DatabaseTableHelper {
  /// 分页获取未同步的数据采集记录（排除指定 UIDs）
  Future<List<DataCollectionRecordEntity>> getUnsyncedCollectionRecordsPaged(
    String? userCode, {
    required int page,
    required int pageSize,
    List<String> excludeUids = const [],
  }) async {
    if (userCode == null || userCode == "") {
      return [];
    }
    final db = await database;

    final userCondition = buildUserCodeCondition(userCode);
    final deleteCondition = buildisDeletedCondition();
    var combined = combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 排除失败多次的记录
    String? whereClause = combined.where;
    List<dynamic> whereArgs = List.from(combined.args);

    if (excludeUids.isNotEmpty) {
      final placeholders = List.filled(excludeUids.length, '?').join(',');
      whereClause = '$whereClause AND uid NOT IN ($placeholders)';
      whereArgs.addAll(excludeUids);
    }

    // 分页查询记录
    final recordMaps = await db.query(
      'DataCollectionRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'createDateTime ASC',
      limit: pageSize,
      offset: page * pageSize,
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 提取所有 record UIDs 并加载 packets
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'DataCollectionPacket',
      where:
          'dataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
    );

    // 按 recordUId 分组 packets
    final Map<String, List<DataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['dataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!.add(DataCollectionPacketEntity.fromMap(packetMap));
    }

    // 组装 records 和 packets
    final records = <DataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = DataCollectionRecordEntity.fromMap(recordMap);
      record.packets = packetsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[AppDatabase] 查询未同步数据采集记录: ${records.length} 条 (page=$page, excludes=${excludeUids.length})');
    return records;
  }

  Future<List<DataCollectionRecordEntity>> getUnsyncedCollectionRecords(
    String? userCode,
  ) async {
    final db = await database;

    // 1. 构建查询条件
    final userCondition = buildUserCodeCondition(userCode, bSync: true);
    final deleteCondition = buildisDeletedCondition();
    final combined = combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 2. 查询所有未同步的记录
    final recordMaps = await db.query(
      'DataCollectionRecord',
      where: combined.where,
      whereArgs: combined.args,
      orderBy: 'createDateTime DESC',
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 3. 提取所有 record UIDs
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();

    // 4. 一次性查询所有 packets（使用 IN 子句）
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'DataCollectionPacket',
      where:
          'dataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'createDateTime ASC',
    );

    // 5. 将 packets 按 recordUId 分组
    final Map<String, List<DataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['dataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!.add(DataCollectionPacketEntity.fromMap(packetMap));
    }

    // 6. 组装 records 和 packets
    final records = <DataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = DataCollectionRecordEntity.fromMap(recordMap);
      final recordUid = record.uid;
      record.packets = packetsMap[recordUid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[优化查询] 数据采集记录: ${records.length} 条, packets: ${packetMaps.length} 条');
    return records;
  }

  Future<int> batchMarkCollectionRecordsAsSynced(
      List<UploadResponseId> successRecordUIds) async {
    if (successRecordUIds.isEmpty) return 0;
    final db = await database;
    final now = DateTime.now().toIso8601String();
    int count = 0;
    final batch = db.batch();

    for (final item in successRecordUIds) {
      batch.rawUpdate(
        'UPDATE DataCollectionRecord SET syncStatus = 1, updateDateTime = ? WHERE uid = ? AND version <= ?',
        [now, item.uId, item.version],
      );
    }
    final results = await batch.commit();
    count = results.fold<int>(0, (sum, v) => sum + (v as int? ?? 0));
    debugPrint('[AppDatabase] 批量记录已同步: $count 条');
    return count;
  }

  /// 查询数据采集记录（支持预加载 packets）
  Future<List<DataCollectionRecordEntity>> queryDataCollectionRecordsBasic({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
    bool loadPackets = false, // 新增：是否预加载 packets
  }) async {
    // 【调试日志】记录查询参数
    Log.d(
        '[DataCollection] 查询参数: userCode=$userCode, startTime=$startTime, endTime=$endTime, page=$page, pageSize=$pageSize');

    final userCondition = buildUserCodeCondition(userCode);
    final timeCondition = buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final deleteCondition = buildisDeletedCondition();
    final searchCondition = buildSearchConditionCollect(searchKeyword);

    final combined = combineConditions([
      userCondition,
      timeCondition,
      searchCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    // 【调试日志】记录组合条件
    Log.d('[DataCollection] SQL条件: ${combined.where}');
    Log.d('[DataCollection] SQL参数: ${combined.args}');

    final records = await getDataCollectionRecordsPaged(
      where: combined.where,
      whereArgs: combined.args,
      page: page,
      pageSize: pageSize,
    );

    // 【调试日志】记录查询结果
    Log.d('[DataCollection] 查询结果: ${records.length} 条记录');

    // 如果需要预加载 packets
    if (loadPackets && records.isNotEmpty) {
      await _batchLoadCollectionPackets(records);
    }

    return records;
  }

  /// 批量加载数据采集记录的 packets
  Future<void> _batchLoadCollectionPackets(
    List<DataCollectionRecordEntity> records,
  ) async {
    if (records.isEmpty) return;

    final db = await database;
    final recordUids = records.map((r) => r.uid).toList();
    final placeholders = List.filled(recordUids.length, '?').join(',');

    final packetMaps = await db.query(
      'DataCollectionPacket',
      where:
          'dataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
    );

    // 按 recordUId 分组
    final Map<String, List<DataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['dataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!.add(DataCollectionPacketEntity.fromMap(packetMap));
    }

    // 附加到 records
    for (var record in records) {
      record.packets = packetsMap[record.uid] ?? [];
    }
  }

  /// 分页查询数据采集记录
  Future<List<DataCollectionRecordEntity>> getDataCollectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    final db = await database;
    final offset = page * pageSize;

    // 【调试日志】记录数据库路径
    Log.d('[DataCollection] 数据库路径: ${db.path}');

    final buffer = StringBuffer();
    buffer.write('SELECT r.*, (');
    buffer.write(' SELECT COUNT(*) FROM DataCollectionPacket p ');
    buffer.write(' WHERE p.dataCollectionRecordUId = r.uid ');
    buffer.write('   AND (p.isDeleted IS NULL OR p.isDeleted = 0)');
    buffer.write(') AS subDataCount ');
    buffer.write('FROM DataCollectionRecord r ');

    List<dynamic> args = [];
    if (where != null && where.isNotEmpty) {
      buffer.write('WHERE $where ');
      args.addAll(whereArgs ?? []);
    }

    buffer.write('ORDER BY r.createDateTime DESC ');
    buffer.write('LIMIT $pageSize OFFSET $offset');

    final sql = buffer.toString();
    // 【调试日志】记录完整SQL
    Log.d('[DataCollection] 执行SQL: $sql');
    Log.d('[DataCollection] SQL参数: $args');

    final maps = await db.rawQuery(sql, args);

    // 【调试日志】记录原始查询结果
    Log.d('[DataCollection] rawQuery结果: ${maps.length} 条');
    if (maps.isNotEmpty) {
      Log.d('[DataCollection] 第一条数据: ${maps.first}');
    }

    // 【调试日志】先查询表中所有数据数量（不带条件）
    try {
      final totalCount = await db
          .rawQuery('SELECT COUNT(*) as count FROM DataCollectionRecord');
      Log.d('[DataCollection] 表中总记录数(无条件): ${totalCount.first['count']}');

      final notDeletedCount = await db.rawQuery(
          'SELECT COUNT(*) as count FROM DataCollectionRecord WHERE isDeleted IS NULL OR isDeleted = 0');
      Log.d('[DataCollection] 未删除记录数: ${notDeletedCount.first['count']}');

      final dataStatus1Count = await db.rawQuery(
          'SELECT COUNT(*) as count FROM DataCollectionRecord WHERE dataStatus = 1');
      Log.d(
          '[DataCollection] dataStatus=1记录数: ${dataStatus1Count.first['count']}');
    } catch (e) {
      Log.e('[DataCollection] 调试查询失败', error: e);
    }

    return maps.map((e) => DataCollectionRecordEntity.fromMap(e)).toList();
  }

  /// 获取数据采集记录总数
  Future<int> getDataCollectionRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    // 【调试日志】记录查询参数
    Log.d(
        '[DataCollection] getCount参数: userCode=$userCode, startTime=$startTime, endTime=$endTime, searchKeyword=$searchKeyword');

    final userCondition = buildUserCodeCondition(userCode);
    final timeCondition = buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final searchCondition = buildSearchConditionCollect(searchKeyword);
    final deleteCondition = buildisDeletedCondition();

    final combined = combineConditions([
      userCondition,
      timeCondition,
      searchCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    final db = await database;

    // 【调试日志】记录数据库路径
    Log.d('[DataCollection] getCount数据库路径: ${db.path}');

    final sql =
        'SELECT COUNT(*) as count FROM DataCollectionRecord WHERE ${combined.where}';
    Log.d('[DataCollection] getCount SQL: $sql');
    Log.d('[DataCollection] getCount 参数: ${combined.args}');

    final result = await db.rawQuery(sql, combined.args);
    final count = Sqflite.firstIntValue(result) ?? 0;

    Log.d('[DataCollection] getCount 结果: $count');

    return count;
  }

  /// 获取数据采集包数据
  Future<List<DataCollectionPacketEntity>> getDataCollectionPacketsById(
    String strId,
  ) async {
    return await getDataCollectionPackets(
      where:
          'dataCollectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: [strId],
    );
  }

  Future<List<DataCollectionPacketEntity>> getDataCollectionPackets({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataCollectionPacket',
      where: where,
      whereArgs: whereArgs,
    );
    return maps.map((map) => DataCollectionPacketEntity.fromMap(map)).toList();
  }

  Future<int> insertDataCollectionPacket(
    DataCollectionPacketEntity entity,
  ) async {
    return await insert('DataCollectionPacket', entity.toMap(true));
  }

  Future<int> updateDataCollectionPacket(
    DataCollectionPacketEntity entity,
  ) async {
    return await update(
      'DataCollectionPacket',
      entity.toMap(true),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataCollectionPacket(String uid, {String? userCode}) async {
    final db = await database;
    int result = 0;

    await db.transaction((txn) async {
      // 记录删除操作
      if (userCode != null) {
        await txn.insert('DataDeletedRecord', {
          'uid': const Uuid().v4(),
          'recordUid': uid,
          'tableName': 'DataCollectionPacket',
          'userCode': userCode,
          'syncStatus': 0,
          'createDateTime': DateTime.now().toIso8601String(),
          'updateDateTime': DateTime.now().toIso8601String(),
          'isDeleted': 0,
          'version': 1,
        });
      }

      // 执行删除
      result = await txn.delete(
        'DataCollectionPacket',
        where: 'uid = ?',
        whereArgs: [uid],
      );
    });

    return result;
  } // ==================== 数据采集记录相关 ====================

  Future<int> insertDataCollectionRecord(
    DataCollectionRecordEntity entity,
  ) async {
    return await insert('DataCollectionRecord', entity.toMap(true));
  }

  Future<bool> updateCollectionRecordStatus(String uid, int status) async {
    debugPrint("更新巡检记录状态: uid=$uid, status=$status");
    final db = await database;
    return await db.rawUpdate(
          '''
          UPDATE DataCollectionRecord 
          SET dataStatus = ?,
              updateDateTime = ?,
              syncStatus = 0,
              version = version + 1
          WHERE uid = ?
          ''',
          [status, DateTime.now().toIso8601String(), uid],
        ) >
        0;
  }

  Future<List<DataCollectionRecordEntity>> getDataCollectionRecords({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataCollectionRecord',
      where: where,
      whereArgs: whereArgs,
    );
    return maps.map((map) => DataCollectionRecordEntity.fromMap(map)).toList();
  }

  Future<int> updateDataCollectionRecord(
    DataCollectionRecordEntity entity,
  ) async {
    return await update(
      'DataCollectionRecord',
      entity.toMap(true),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> updateDataCollectionRecordName(
    String uid,
    String reportName,
  ) async {
    final db = await database;
    return await db.rawUpdate(
      '''
      UPDATE DataCollectionRecord
      SET showName = ?,
          updateDateTime = ?,
          syncStatus = 0,
          version = version + 1
      WHERE uid = ?
      ''',
      [reportName.trim(), DateTime.now().toIso8601String(), uid],
    );
  }

  Future<int> deleteDataCollectionRecord(String uid, {String? userCode}) async {
    final db = await database;
    int result = 0;

    await db.transaction((txn) async {
      // 记录删除操作
      if (userCode != null) {
        await txn.insert('DataDeletedRecord', {
          'uid': const Uuid().v4(),
          'recordUid': uid,
          'tableName': 'DataCollectionRecord',
          'userCode': userCode,
          'syncStatus': 0,
          'createDateTime': DateTime.now().toIso8601String(),
          'updateDateTime': DateTime.now().toIso8601String(),
          'isDeleted': 0,
          'version': 1,
        });
      }

      // 执行删除
      result = await txn.delete(
        'DataCollectionRecord',
        where: 'uid = ?',
        whereArgs: [uid],
      );
    });

    return result;
  }

  /// 批量软删除数据采集记录
  Future<void> deleteDataCollectionRecords(List<String> uids,
      {String? userCode}) async {
    if (uids.isEmpty) return;

    final db = await database;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 记录删除操作
      if (userCode != null) {
        for (var uid in uids) {
          await txn.insert('DataDeletedRecord', {
            'uid': const Uuid().v4(),
            'recordUid': uid,
            'tableName': 'DataCollectionRecord',
            'userCode': userCode,
            'syncStatus': 0,
            'createDateTime': now,
            'updateDateTime': now,
            'isDeleted': 0,
            'version': 1,
          });
        }
      }

      // 执行软删除（一次性删除）
      if (uids.isNotEmpty) {
        final placeholders = List.filled(uids.length, '?').join(',');
        await txn.delete(
          'DataCollectionRecord',
          where: 'uid IN ($placeholders)',
          whereArgs: uids,
        );
      }
    });
  }

  /// 批量软删除数据采集数据包
  Future<void> deleteDataCollectionPackets(List<String> uids,
      {String? userCode}) async {
    if (uids.isEmpty) return;

    final db = await database;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 记录删除操作
      if (userCode != null) {
        for (var uid in uids) {
          await txn.insert('DataDeletedRecord', {
            'uid': const Uuid().v4(),
            'recordUid': uid,
            'tableName': 'DataCollectionPacket',
            'userCode': userCode,
            'syncStatus': 0,
            'createDateTime': now,
            'updateDateTime': now,
            'isDeleted': 0,
            'version': 1,
          });
        }
      }

      // 执行软删除（一次性删除）
      if (uids.isNotEmpty) {
        final placeholders = List.filled(uids.length, '?').join(',');
        await txn.delete(
          'DataCollectionPacket',
          where: 'uid IN ($placeholders)',
          whereArgs: uids,
        );
      }
    });
  }

  Future<int> archiveOldCollectionRecords({
    int days = 90,
    bool hardDelete = false,
  }) async {
    final db = await database;
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final cutoffTime = cutoffDate.toIso8601String();

    if (hardDelete) {
      final records = await db.query(
        'DataCollectionRecord',
        columns: ['uid'],
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );

      int deletedCount = 0;
      for (var record in records) {
        final uid = record['uid'] as String;

        await db.delete(
          'DataCollectionPacket',
          where: 'dataCollectionRecordUId = ?',
          whereArgs: [uid],
        );

        await db.delete(
          'DataCollectionRecord',
          where: 'uid = ?',
          whereArgs: [uid],
        );

        deletedCount++;
      }
      // 新增：同时归档原始数据
      return deletedCount;
    } else {
      return await db.delete(
        'DataCollectionRecord',
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );
    }
  }

  Future<List<DataCollectionRecordEntity>> getCollectionRecordsByUids(
      List<String> uids,
      {bool loadPackets = true}) async {
    if (uids.isEmpty) return [];

    final db = await database;
    final placeholders = List.filled(uids.length, '?').join(',');

    final recordMaps = await db.query(
      'DataCollectionRecord',
      where: 'uid IN ($placeholders)',
      whereArgs: uids,
    );

    final records =
        recordMaps.map((m) => DataCollectionRecordEntity.fromMap(m)).toList();

    if (loadPackets && records.isNotEmpty) {
      await _batchLoadCollectionPackets(records);
    }

    return records;
  }

  /// 标记数据采集记录为已同步
  Future<int> markCollectionRecordAsSynced(
    String uid,
    String? serverupdateDateTime,
  ) async {
    await update(
      'DataCollectionRecord',
      {
        'syncStatus': 1,
        'updateDateTime': DateTime.now().toIso8601String(),
      },
      where: 'uid = ?',
      whereArgs: [uid],
    );
    return 0;
  }

  /// 修改：从服务器同步一批数据到本地（覆盖策略）
  ///
  Future<DateTime?> syncDataFromServer<T extends BaseSyncEntity>({
    required String tableName,
    required List<T> records,
  }) async {
    return await syncDataBaseFromServer(
        database: await database, tableName: tableName, records: records);
  }

  /// 处理服务器端删除的记录（本地也标记删除）
  Future<void> syncDeletedCollectionRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;

    final db = await database;
    final batch = db.batch();

    final placeholders = List.filled(deletedUids.length, '?').join(',');
    batch.delete(
      'DataCollectionPacket',
      where: 'dataCollectionRecordUId IN ($placeholders)',
      whereArgs: deletedUids,
    );
    batch.delete(
      'DataCollectionRecord',
      where: 'uid IN ($placeholders)', // uid IN (?,?,?)
      whereArgs: deletedUids, // ['id1', 'id2', 'id3']
    );

    await batch.commit(noResult: true);
  }

  Future<bool> deleteCollectionData(String strCollectionDataUId,
      {String? userCode}) async {
    try {
      final db = await database;

      await db.transaction((txn) async {
        final now = DateTime.now().toIso8601String();

        // 记录删除操作 - Record
        if (userCode != null) {
          await txn.insert('DataDeletedRecord', {
            'uid': const Uuid().v4(),
            'recordUid': strCollectionDataUId,
            'tableName': 'DataCollectionRecord',
            'userCode': userCode,
            'syncStatus': 0,
            'createDateTime': now,
            'updateDateTime': now,
            'isDeleted': 0,
            'version': 1,
          });

          // 记录关联 Packet 的删除
          final packets = await txn.query(
            'DataCollectionPacket',
            columns: ['uid'],
            where: 'dataCollectionRecordUId = ?',
            whereArgs: [strCollectionDataUId],
          );

          for (var packet in packets) {
            await txn.insert('DataDeletedRecord', {
              'uid': const Uuid().v4(),
              'recordUid': packet['uid'],
              'tableName': 'DataCollectionPacket',
              'userCode': userCode,
              'syncStatus': 0,
              'createDateTime': now,
              'updateDateTime': now,
              'isDeleted': 0,
              'version': 1,
            });
          }
        }

        // 删除数据采集包
        await txn.delete(
          'DataCollectionPacket',
          where: 'dataCollectionRecordUId = ?',
          whereArgs: [strCollectionDataUId],
        );

        // 删除数据采集记录
        await txn.delete(
          'DataCollectionRecord',
          where: 'uid = ?',
          whereArgs: [strCollectionDataUId],
        );
      });

      return true;
    } catch (e) {
      debugPrint("删除采集数据失败: $e");
      return false;
    }
  }
}
