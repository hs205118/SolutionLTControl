import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

mixin RawDataCollectionDaoMixin on DatabaseBase
    implements QueryBuilderMixin, DatabaseTableHelper {
  /// 分页获取未同步的原始数据采集记录
  Future<List<RawDataCollectionRecordEntity>>
      getUnsyncedRawCollectionRecordsPaged(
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

    String? whereClause = combined.where;
    List<dynamic> whereArgs = List.from(combined.args);

    if (excludeUids.isNotEmpty) {
      final placeholders = List.filled(excludeUids.length, '?').join(',');
      whereClause = '$whereClause AND uid NOT IN ($placeholders)';
      whereArgs.addAll(excludeUids);
    }

    final recordMaps = await db.query(
      'RawDataCollectionRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'createDateTime ASC',
      limit: pageSize,
      offset: page * pageSize,
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 加载 packets
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'RawDataCollectionPacket',
      where:
          'rawDataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
    );

    final Map<String, List<RawDataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['rawDataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!
          .add(RawDataCollectionPacketEntity.fromMap(packetMap));
    }

    final records = <RawDataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = RawDataCollectionRecordEntity.fromMap(recordMap);
      record.packets = packetsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint('[AppDatabase] 查询未同步原始数据采集记录: ${records.length} 条 (page=$page)');
    return records;
  }

  Future<List<RawDataCollectionRecordEntity>> getUnsyncedRawCollectionRecords(
    String? userCode,
  ) async {
    final db = await database;

    final userCondition = buildUserCodeCondition(userCode);
    final deleteCondition = buildisDeletedCondition();
    final combined = combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 查询所有未同步的记录
    final recordMaps = await db.query(
      'RawDataCollectionRecord',
      where: combined.where,
      whereArgs: combined.args,
      orderBy: 'createDateTime DESC',
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 提取所有 record UIDs
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();

    // 一次性查询所有 packets
    final placeholders = List.filled(recordUids.length, '?').join(',');
    final packetMaps = await db.query(
      'RawDataCollectionPacket',
      where:
          'rawDataCollectionRecordUId IN ($placeholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'createDateTime ASC',
    );

    // 将 packets 按 recordUId 分组
    final Map<String, List<RawDataCollectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final recordUid = packetMap['rawDataCollectionRecordUId'] as String;
      packetsMap.putIfAbsent(recordUid, () => []);
      packetsMap[recordUid]!
          .add(RawDataCollectionPacketEntity.fromMap(packetMap));
    }

    // 组装 records 和 packets
    final records = <RawDataCollectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = RawDataCollectionRecordEntity.fromMap(recordMap);
      record.packets = packetsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[优化查询] 原始数据采集记录: ${records.length} 条, packets: ${packetMaps.length} 条');
    return records;
  }

  Future<int> batchMarkRawCollectionRecordsAsSynced(
      List<UploadResponseId> successRecordUIds) async {
    if (successRecordUIds.isEmpty) return 0;
    final db = await database;
    final now = DateTime.now().toIso8601String();
    int count = 0;
    final batch = db.batch();

    for (final item in successRecordUIds) {
      batch.rawUpdate(
        'UPDATE RawDataCollectionRecord SET syncStatus = 1, updateDateTime = ? WHERE uid = ? AND version <= ?',
        [now, item.uId, item.version],
      );
    }
    final results = await batch.commit();
    count = results.fold<int>(0, (sum, v) => sum + (v as int? ?? 0));
    debugPrint('[AppDatabase] 批量记录已同步: $count 条');
    return count;
  }

  Future<int> insertRawDataCollectionPacket(
    RawDataCollectionPacketEntity entity,
  ) async {
    return await insert('RawDataCollectionPacket', entity.toMap(true));
  }

  // ==================== 原始数据采集记录相关 ====================

  Future<int> insertRawDataCollectionRecord(
    RawDataCollectionRecordEntity entity,
  ) async {
    return await insert('RawDataCollectionRecord', entity.toMap(true));
  }

  Future<bool> updateRawCollectionRecordStatus(String uid, int status) async {
    final db = await database;
    return await db.rawUpdate(
          '''
          UPDATE RawDataCollectionRecord 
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

  /// 批量软删除原始数据采集记录
  Future<bool> deleteRawDataCollectionRecords(List<String> uids,
      {String? userCode}) async {
    if (uids.isEmpty) return true;

    final db = await database;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 记录删除操作
      if (userCode != null) {
        for (var uid in uids) {
          await txn.insert('DataDeletedRecord', {
            'uid': const Uuid().v4(),
            'recordUid': uid,
            'tableName': 'RawDataCollectionRecord',
            'userCode': userCode,
            'syncStatus': 0,
            'createDateTime': now,
            'updateDateTime': now,
            'isDeleted': 0,
            'version': 1,
          });
        }
      }

      // 执行软删除（一次性更新）
      if (uids.isNotEmpty) {
        final placeholders = List.filled(uids.length, '?').join(',');
        await txn.delete(
          'RawDataCollectionRecord',
          where: 'uid IN ($placeholders)',
          whereArgs: uids,
        );
      }
    });

    return true;
  }

  /// 新增：归档旧的原始数据采集记录
  Future<int> archiveOldRawCollectionRecords({
    int days = 90,
    bool hardDelete = false,
  }) async {
    final db = await database;
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final cutoffTime = cutoffDate.toIso8601String();

    if (hardDelete) {
      final records = await db.query(
        'RawDataCollectionRecord',
        columns: ['uid'],
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );
      for (var record in records) {
        await db.delete(
          'RawDataCollectionPacket',
          where: 'rawDataCollectionRecordUId = ?',
          whereArgs: [record['uid']],
        );
      }
      return await db.delete(
        'RawDataCollectionRecord',
        where: 'createDateTime < ?',
        whereArgs: [cutoffTime],
      );
    } else {
      return await db.delete(
        'RawDataCollectionRecord',
        where: 'createDateTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );
    }
  }

  /// 新增：标记原始数据采集记录为已同步
  Future<int> markRawCollectionRecordAsSynced(
    String uid,
    String? serverupdateDateTime,
  ) async {
    await update(
      'RawDataCollectionRecord',
      {
        'syncStatus': 1,
        'updateDateTime': DateTime.now().toIso8601String(),
      },
      where: 'uid = ?',
      whereArgs: [uid],
    );
    return 0;
  }

  /// 修改：从服务器同步一批原始数据采集记录到本地
  Future<void> syncRawCollectionRecordsFromServer(
      List<RawDataCollectionRecordEntity> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (var record in records) {
        final existing = await txn.query('RawDataCollectionRecord',
            where: 'uid = ?', whereArgs: [record.uid]);
        final recordMap = record.toMap(true)..['syncStatus'] = 1;
        if (existing.isNotEmpty) {
          await txn.update('RawDataCollectionRecord', recordMap,
              where: 'uid = ?', whereArgs: [record.uid]);
          await txn.delete('RawDataCollectionPacket',
              where: 'rawDataCollectionRecordUId = ?', whereArgs: [record.uid]);
        } else {
          await txn.insert('RawDataCollectionRecord', recordMap);
        }
        if (record.packets != null) {
          for (var packet in record.packets!) {
            await txn.insert('RawDataCollectionPacket', packet.toMap(true));
          }
        }
      }
    });
  }

  /// 新增：从服务器同步原始数据采集记录到本地
  Future<void> syncRawCollectionRecordFromServer(
    RawDataCollectionRecordEntity record,
    List<RawDataCollectionPacketEntity> packets,
  ) async {
    final db = await database;

    await db.transaction((txn) async {
      final existing = await txn.query(
        'RawDataCollectionRecord',
        where: 'uid = ?',
        whereArgs: [record.uid],
      );

      if (existing.isNotEmpty) {
        await txn.update(
          'RawDataCollectionRecord',
          {...record.toMap(true), 'syncStatus': 1},
          where: 'uid = ?',
          whereArgs: [record.uid],
        );
        await txn.delete(
          'RawDataCollectionPacket',
          where: 'rawDataCollectionRecordUId = ?',
          whereArgs: [record.uid],
        );
      } else {
        await txn.insert('RawDataCollectionRecord',
            {...record.toMap(true), 'syncStatus': 1});
      }

      for (var packet in packets) {
        await txn.insert('RawDataCollectionPacket', packet.toMap(true));
      }
    });
  }

  /// 新增：处理服务器端删除的原始数据记录
  Future<void> syncDeletedRawCollectionRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;

    final db = await database;
    final batch = db.batch();
    DateTime.now().toIso8601String();

    final placeholders = List.filled(deletedUids.length, '?').join(',');
    batch.delete(
      'RawDataCollectionPacket',
      where: 'rawDataCollectionRecordUId IN ($placeholders)',
      whereArgs: deletedUids,
    );
    batch.delete(
      'RawDataCollectionRecord',
      where: 'uid IN ($placeholders)', // uid IN (?,?,?)
      whereArgs: deletedUids, // ['id1', 'id2', 'id3']
    );

    await batch.commit(noResult: true);
  }

  /// 新增：查询原始数据采集记录基本信息（支持分页）
  Future<List<RawDataCollectionRecordEntity>>
      queryRawDataCollectionRecordsBasic({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    String? uidPrefix,
    int page = 0,
    int pageSize = 20,
  }) async {
    final userCondition = buildUserCodeCondition(userCode);
    final timeCondition = buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final deleteCondition = buildisDeletedCondition();
    final keyword = searchKeyword?.trim();
    final keywordCondition = keyword == null || keyword.isEmpty
        ? QueryCondition(where: null, args: [])
        : QueryCondition(
            where: '(showName LIKE ? OR uid LIKE ?)',
            args: ['%$keyword%', '%$keyword%'],
          );
    final prefixCondition = uidPrefix == null || uidPrefix.isEmpty
        ? QueryCondition(where: null, args: [])
        : QueryCondition(where: 'uid LIKE ?', args: ['$uidPrefix%']);

    final combined = combineConditions([
      userCondition,
      timeCondition,
      deleteCondition,
      keywordCondition,
      prefixCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    return await getRawDataCollectionRecordsPaged(
      where: combined.where,
      whereArgs: combined.args,
      page: page,
      pageSize: pageSize,
    );
  }

  /// 新增：分页查询原始数据采集记录
  Future<List<RawDataCollectionRecordEntity>> getRawDataCollectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    final db = await database;
    final offset = page * pageSize;

    final buffer = StringBuffer();
    buffer.write('SELECT r.*, (');
    buffer.write(' SELECT COUNT(*) FROM RawDataCollectionPacket p ');
    buffer.write(' WHERE p.rawDataCollectionRecordUId = r.uid ');
    buffer.write(' AND (p.isDeleted IS NULL OR p.isDeleted = 0)');
    buffer.write(') AS subDataCount ');
    buffer.write('FROM RawDataCollectionRecord r ');

    List<dynamic> args = [];
    if (where != null && where.isNotEmpty) {
      buffer.write('WHERE $where ');
      args.addAll(whereArgs ?? []);
    }

    buffer.write('ORDER BY r.createDateTime DESC ');
    buffer.write('LIMIT $pageSize OFFSET $offset');

    final maps = await db.rawQuery(buffer.toString(), args);
    return maps.map((e) => RawDataCollectionRecordEntity.fromMap(e)).toList();
  }

  /// 新增：获取原始数据采集记录总数
  Future<int> getRawDataCollectionRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    String? uidPrefix,
  }) async {
    final userCondition = buildUserCodeCondition(userCode);
    final timeCondition = buildTimeRangeCondition(
      timeColumn: 'createDateTime',
      startTime: startTime,
      endTime: endTime,
    );
    final deleteCondition = buildisDeletedCondition();
    final keyword = searchKeyword?.trim();
    final keywordCondition = keyword == null || keyword.isEmpty
        ? QueryCondition(where: null, args: [])
        : QueryCondition(
            where: '(showName LIKE ? OR uid LIKE ?)',
            args: ['%$keyword%', '%$keyword%'],
          );
    final prefixCondition = uidPrefix == null || uidPrefix.isEmpty
        ? QueryCondition(where: null, args: [])
        : QueryCondition(where: 'uid LIKE ?', args: ['$uidPrefix%']);

    final combined = combineConditions([
      userCondition,
      timeCondition,
      deleteCondition,
      keywordCondition,
      prefixCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM RawDataCollectionRecord WHERE ${combined.where}',
      combined.args,
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> updateRawDataCollectionRecordName(
    String uid,
    String reportName,
  ) async {
    final db = await database;
    return await db.update(
      'RawDataCollectionRecord',
      {
        'showName': reportName.trim(),
        'updateDateTime': DateTime.now().toIso8601String(),
        'syncStatus': 0,
        'version': 1,
      },
      where: 'uid = ?',
      whereArgs: [uid],
    );
  }

  /// 新增：获取原始数据采集包数据
  Future<List<RawDataCollectionPacketEntity>> getRawDataCollectionPacketsById(
    String strId,
  ) async {
    final maps = await query(
      'RawDataCollectionPacket',
      where:
          'rawDataCollectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: [strId],
    );
    return maps
        .map((map) => RawDataCollectionPacketEntity.fromMap(map))
        .toList();
  }

  /// 新增：通用获取原始数据包方法
  Future<List<RawDataCollectionRecordEntity>> getRawDataCollectionRecords({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'RawDataCollectionRecord',
      where: where,
      whereArgs: whereArgs,
    );
    return maps
        .map((map) => RawDataCollectionRecordEntity.fromMap(map))
        .toList();
  }

  // ==================== 数据采集记录查询（优化版） ====================

  Future<bool> deleteRawDataCollectionData(String strCollectionDataUId,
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
            'tableName': 'RawDataCollectionRecord',
            'userCode': userCode,
            'syncStatus': 0,
            'createDateTime': now,
            'updateDateTime': now,
            'isDeleted': 0,
            'version': 1,
          });

          // 记录关联 Packet 的删除
          final packets = await txn.query(
            'RawDataCollectionPacket',
            columns: ['uid'],
            where: 'rawDataCollectionRecordUId = ?',
            whereArgs: [strCollectionDataUId],
          );

          for (var packet in packets) {
            await txn.insert('DataDeletedRecord', {
              'uid': const Uuid().v4(),
              'recordUid': packet['uid'],
              'tableName': 'RawDataCollectionPacket',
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
          'RawDataCollectionPacket',
          where: 'rawDataCollectionRecordUId = ?',
          whereArgs: [strCollectionDataUId],
        );

        // 删除数据采集记录
        await txn.delete(
          'RawDataCollectionRecord',
          where: 'uid = ?',
          whereArgs: [strCollectionDataUId],
        );
      });

      return true;
    } catch (e) {
      debugPrint("删除原始采集数据失败: $e");
      return false;
    }
  }
}
