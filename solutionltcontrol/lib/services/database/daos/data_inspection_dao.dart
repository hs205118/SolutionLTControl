import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_point_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/database_table_helper.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

mixin DataInspectionDaoMixin on DatabaseBase
    implements QueryBuilderMixin, DatabaseTableHelper {
  /// 分页获取未同步的巡检记录
  Future<List<DataInspectionRecordEntity>> getUnsyncedInspectionRecordsPaged(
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
      'DataInspectionRecord',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'inspectionTime ASC',
      limit: pageSize,
      offset: page * pageSize,
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 加载 points 和 packets（三级关联）
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();
    final recordPlaceholders = List.filled(recordUids.length, '?').join(',');

    final pointMaps = await db.query(
      'DataInspectionPoint',
      where:
          'dataInspectionRecordUId IN ($recordPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'pointOrder ASC',
    );

    if (pointMaps.isNotEmpty) {
      final pointUids = pointMaps.map((m) => m['uid'] as String).toList();
      final pointPlaceholders = List.filled(pointUids.length, '?').join(',');

      final packetMaps = await db.query(
        'DataInspectionPacket',
        where:
            'dataInspectionPointUId IN ($pointPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: pointUids,
      );

      // 按 pointUId 分组 packets
      final Map<String, List<DataInspectionPacketEntity>> packetsMap = {};
      for (var packetMap in packetMaps) {
        final pointUid = packetMap['dataInspectionPointUId'] as String;
        packetsMap.putIfAbsent(pointUid, () => []);
        packetsMap[pointUid]!
            .add(DataInspectionPacketEntity.fromMap(packetMap));
      }

      // 按 recordUId 分组 points
      final Map<String, List<DataInspectionPointEntity>> pointsMap = {};
      for (var pointMap in pointMaps) {
        final recordUid = pointMap['dataInspectionRecordUId'] as String;
        final point = DataInspectionPointEntity.fromMap(pointMap);
        point.packets = packetsMap[point.uid] ?? [];
        pointsMap.putIfAbsent(recordUid, () => []);
        pointsMap[recordUid]!.add(point);
      }

      // 组装 records
      final records = <DataInspectionRecordEntity>[];
      for (var recordMap in recordMaps) {
        final record = DataInspectionRecordEntity.fromMap(recordMap);
        record.points = pointsMap[record.uid] ?? [];
        records.add(record);
      }

      debugPrint('[AppDatabase] 查询未同步巡检记录: ${records.length} 条 (page=$page)');
      return records;
    }

    // 没有 points 的情况
    return recordMaps
        .map((m) => DataInspectionRecordEntity.fromMap(m)..points = [])
        .toList();
  }

  Future<List<DataInspectionRecordEntity>> getUnsyncedInspectionRecords(
    String? userCode,
  ) async {
    final db = await database;

    final userCondition = buildUserCodeCondition(userCode, bSync: true);
    final deleteCondition = buildisDeletedCondition();
    final combined = combineConditions([
      userCondition,
      deleteCondition,
      QueryCondition(where: 'syncStatus = 0 AND dataStatus = 1', args: []),
    ]);

    // 1. 查询所有未同步的记录
    final recordMaps = await db.query(
      'DataInspectionRecord',
      where: combined.where,
      whereArgs: combined.args,
      orderBy: 'inspectionTime DESC',
    );

    if (recordMaps.isEmpty) {
      return [];
    }

    // 2. 提取所有 record UIDs
    final recordUids = recordMaps.map((m) => m['uid'] as String).toList();

    // 3. 一次性查询所有 points
    final recordPlaceholders = List.filled(recordUids.length, '?').join(',');
    final pointMaps = await db.query(
      'DataInspectionPoint',
      where:
          'dataInspectionRecordUId IN ($recordPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'pointOrder ASC',
    );

    if (pointMaps.isEmpty) {
      // 如果没有 points，直接返回空 points 的 records
      return recordMaps
          .map((m) => DataInspectionRecordEntity.fromMap(m)..points = [])
          .toList();
    }

    // 4. 提取所有 point UIDs
    final pointUids = pointMaps.map((m) => m['uid'] as String).toList();

    // 5. 一次性查询所有 packets
    final pointPlaceholders = List.filled(pointUids.length, '?').join(',');
    final packetMaps = await db.query(
      'DataInspectionPacket',
      where:
          'dataInspectionPointUId IN ($pointPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: pointUids,
      orderBy: 'createDateTime ASC',
    );

    // 6. 将 packets 按 pointUId 分组
    final Map<String, List<DataInspectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final pointUid = packetMap['dataInspectionPointUId'] as String;
      packetsMap.putIfAbsent(pointUid, () => []);
      packetsMap[pointUid]!.add(DataInspectionPacketEntity.fromMap(packetMap));
    }

    // 7. 将 points 按 recordUId 分组，并附加 packets
    final Map<String, List<DataInspectionPointEntity>> pointsMap = {};
    for (var pointMap in pointMaps) {
      final recordUid = pointMap['dataInspectionRecordUId'] as String;
      final point = DataInspectionPointEntity.fromMap(pointMap);
      point.packets = packetsMap[point.uid] ?? [];

      pointsMap.putIfAbsent(recordUid, () => []);
      pointsMap[recordUid]!.add(point);
    }

    // 8. 组装 records、points 和 packets
    final records = <DataInspectionRecordEntity>[];
    for (var recordMap in recordMaps) {
      final record = DataInspectionRecordEntity.fromMap(recordMap);
      record.points = pointsMap[record.uid] ?? [];
      records.add(record);
    }

    debugPrint(
        '[优化查询] 巡检记录: ${records.length} 条, points: ${pointMaps.length} 条, packets: ${packetMaps.length} 条');
    return records;
  }

  /// 批量标记巡检记录为已同步
  Future<int> batchMarkInspectionRecordsAsSynced(
      List<UploadResponseId> successRecordUIds) async {
    if (successRecordUIds.isEmpty) return 0;
    final db = await database;
    final now = DateTime.now().toIso8601String();
    int count = 0;
    final batch = db.batch();

    for (final item in successRecordUIds) {
      batch.rawUpdate(
        'UPDATE DataInspectionRecord SET syncStatus = 1, updateDateTime = ? WHERE uid = ? AND version <= ?',
        [now, item.uId, item.version],
      );
    }
    final results = await batch.commit();
    count = results.fold<int>(0, (sum, v) => sum + (v as int? ?? 0));
    debugPrint('[AppDatabase] 批量标记巡检记录已同步: $count 条');
    return count;
  }

  /// 查询巡检记录（支持预加载 points 和 packets）
  Future<List<DataInspectionRecordEntity>> queryDataInspectionRecordsBasic({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
    bool loadPoints = false, // 新增：是否预加载 points 和 packets
  }) async {
    final userCondition = buildUserCodeCondition(userCode);
    final timeCondition = buildTimeRangeCondition(
      timeColumn: 'inspectionTime',
      startTime: startTime,
      endTime: endTime,
    );
    final searchCondition = buildSearchCondition(searchKeyword);
    final deleteCondition = buildisDeletedCondition();

    final combined = combineConditions([
      userCondition,
      timeCondition,
      searchCondition,
      deleteCondition,
    ]);

    final records = await getDataInspectionRecordsPaged(
      where: combined.where,
      whereArgs: combined.args,
      page: page,
      pageSize: pageSize,
    );

    // 如果需要预加载 points 和 packets
    if (loadPoints && records.isNotEmpty) {
      await _batchLoadInspectionPointsAndPackets(records);
    }

    return records;
  }

  /// 批量加载巡检记录的 points 和 packets（两次查询完成）
  Future<void> _batchLoadInspectionPointsAndPackets(
    List<DataInspectionRecordEntity> records,
  ) async {
    if (records.isEmpty) return;

    final db = await database;

    // 1. 获取所有 record UIDs
    final recordUids = records.map((r) => r.uid).toList();
    final recordPlaceholders = List.filled(recordUids.length, '?').join(',');

    // 2. 一次性查询所有 points
    final pointMaps = await db.query(
      'DataInspectionPoint',
      where:
          'dataInspectionRecordUId IN ($recordPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: recordUids,
      orderBy: 'pointOrder ASC',
    );

    if (pointMaps.isEmpty) {
      // 如果没有 points，设置空列表
      for (var record in records) {
        record.points = [];
      }
      return;
    }

    // 3. 获取所有 point UIDs
    final pointUids = pointMaps.map((m) => m['uid'] as String).toList();
    final pointPlaceholders = List.filled(pointUids.length, '?').join(',');

    // 4. 一次性查询所有 packets
    final packetMaps = await db.query(
      'DataInspectionPacket',
      where:
          'dataInspectionPointUId IN ($pointPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: pointUids,
      orderBy: 'createDateTime ASC',
    );

    // 5. 按 pointUId 分组 packets
    final Map<String, List<DataInspectionPacketEntity>> packetsMap = {};
    for (var packetMap in packetMaps) {
      final pointUid = packetMap['dataInspectionPointUId'] as String;
      packetsMap.putIfAbsent(pointUid, () => []);
      packetsMap[pointUid]!.add(DataInspectionPacketEntity.fromMap(packetMap));
    }

    // 6. 按 recordUId 分组 points，并附加 packets
    final Map<String, List<DataInspectionPointEntity>> pointsMap = {};
    for (var pointMap in pointMaps) {
      final recordUid = pointMap['dataInspectionRecordUId'] as String;
      final point = DataInspectionPointEntity.fromMap(pointMap);
      point.packets = packetsMap[point.uid] ?? [];

      pointsMap.putIfAbsent(recordUid, () => []);
      pointsMap[recordUid]!.add(point);
    }

    // 7. 附加到 records
    for (var record in records) {
      record.points = pointsMap[record.uid] ?? [];
    }
  }

  /// 优化的查询巡检记录方法（完整数据，使用预加载）
  Future<List<DataInspectionRecordEntity>> queryDataInspectionRecords({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    int page = 0,
    int pageSize = 20,
  }) async {
    return await queryDataInspectionRecordsBasic(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      page: page,
      pageSize: pageSize,
      loadPoints: true, // 自动预加载
    );
  }

  /// 分页查询巡检记录
  Future<List<DataInspectionRecordEntity>> getDataInspectionRecordsPaged({
    String? where,
    List<dynamic>? whereArgs,
    int page = 0,
    int pageSize = 20,
  }) async {
    String finalWhere = 'dataStatus = 1';
    List<dynamic> finalWhereArgs = [];

    if (where != null && where.isNotEmpty) {
      finalWhere = '$finalWhere AND ($where)';
      finalWhereArgs.addAll(whereArgs ?? []);
    }

    final offset = page * pageSize;
    final maps = await query(
      'DataInspectionRecord',
      where: finalWhere,
      whereArgs: finalWhereArgs,
      orderBy: 'inspectionTime DESC',
      limit: pageSize,
      offset: offset,
    );
    return maps.map((map) => DataInspectionRecordEntity.fromMap(map)).toList();
  }

  /// 获取巡检记录总数
  Future<int> getDataInspectionRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    final userCondition = buildUserCodeCondition(userCode);
    final timeCondition = buildTimeRangeCondition(
      timeColumn: 'inspectionTime',
      startTime: startTime,
      endTime: endTime,
    );
    final searchCondition = buildSearchCondition(searchKeyword);
    final deleteCondition = buildisDeletedCondition();

    final combined = combineConditions([
      userCondition,
      timeCondition,
      searchCondition,
      deleteCondition,
      QueryCondition(where: 'dataStatus = 1', args: []),
    ]);

    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM DataInspectionRecord WHERE ${combined.where}',
      combined.args,
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 获取巡检测试点数据（优化：批量加载及其Packets）
  Future<List<DataInspectionPointEntity>> getDataInspectionPointsById(
      String strId) async {
    // 1. 获取所有points
    var vPoints = await getDataInspectionPoints(
      where:
          'dataInspectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
      whereArgs: [strId],
    );

    if (vPoints.isEmpty) {
      return [];
    }

    // 2. 批量获取所有packets
    // 提取所有 point UIDs
    final pointUids = vPoints.map((p) => p.uid).toList();
    if (pointUids.isNotEmpty) {
      final pointPlaceholders = List.filled(pointUids.length, '?').join(',');

      // 使用 query 直接查询以支持 orderBy
      final packetMaps = await query(
        'DataInspectionPacket',
        where:
            'dataInspectionPointUId IN ($pointPlaceholders) AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: pointUids,
        orderBy: 'createDateTime ASC',
      );

      final packets =
          packetMaps.map((m) => DataInspectionPacketEntity.fromMap(m)).toList();

      // 3. 将 packets 分组并分配给 points
      final packetMap = <String, List<DataInspectionPacketEntity>>{};
      for (var packet in packets) {
        final pUid = packet.dataInspectionPointUId;
        if (pUid != null) {
          packetMap.putIfAbsent(pUid, () => []).add(packet);
        }
      }

      for (var point in vPoints) {
        point.packets = packetMap[point.uid] ?? [];
      }
    } else {
      for (var point in vPoints) {
        point.packets = [];
      }
    }

    return vPoints;
  }

  Future<List<DataInspectionPointEntity>> getDataInspectionPoints({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataInspectionPoint',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'pointOrder ASC',
    );
    return maps.map((map) => DataInspectionPointEntity.fromMap(map)).toList();
  }

  /// 获取巡检包数据
  Future<List<DataInspectionPacketEntity>> getDataInspectionPackets({
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final maps = await query(
      'DataInspectionPacket',
      where: where,
      whereArgs: whereArgs,
    );
    return maps.map((map) => DataInspectionPacketEntity.fromMap(map)).toList();
  }

  Future<int> insertDataInspectionPacket(
    DataInspectionPacketEntity entity,
  ) async {
    return await insert('DataInspectionPacket', entity.toMap(true));
  }

  Future<int> updateDataInspectionPacket(
    DataInspectionPacketEntity entity,
  ) async {
    return await update(
      'DataInspectionPacket',
      entity.toMap(true),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataInspectionPacket(String uid, {String? userCode}) async {
    final db = await database;
    int result = 0;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 记录删除操作
      if (userCode != null) {
        await txn.insert('DataDeletedRecord', {
          'uid': const Uuid().v4(),
          'recordUid': uid,
          'tableName': 'DataInspectionPacket',
          'userCode': userCode,
          'syncStatus': 0,
          'createDateTime': now,
          'updateDateTime': now,
          'isDeleted': 0,
          'version': 1,
        });
      }

      // 执行删除
      result = await txn.delete(
        'DataInspectionPacket',
        where: 'uid = ?',
        whereArgs: [uid],
      );
    });

    return result;
  }

  /// 批量软删除巡检数据包
  Future<void> deleteDataInspectionPackets(List<String> uids,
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
            'tableName': 'DataInspectionPacket',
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
          'DataInspectionPacket',
          where: 'uid IN ($placeholders)',
          whereArgs: uids,
        );
      }
    });
  }

  // ==================== 数据检查点相关 ====================

  Future<int> insertDataInspectionPoint(
    DataInspectionPointEntity entity,
  ) async {
    return await insert('DataInspectionPoint', entity.toMap(true));
  }

  Future<int> updateDataInspectionPoint(
    DataInspectionPointEntity entity,
  ) async {
    return await update(
      'DataInspectionPoint',
      entity.toMap(true),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> deleteDataInspectionPoint(String uid, {String? userCode}) async {
    final db = await database;
    int result = 0;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 记录删除操作
      if (userCode != null) {
        await txn.insert('DataDeletedRecord', {
          'uid': const Uuid().v4(),
          'recordUid': uid,
          'tableName': 'DataInspectionPoint',
          'userCode': userCode,
          'syncStatus': 0,
          'createDateTime': now,
          'updateDateTime': now,
          'isDeleted': 0,
          'version': 1,
        });
      }

      // 执行删除
      result = await txn.delete(
        'DataInspectionPoint',
        where: 'uid = ?',
        whereArgs: [uid],
      );
    });

    return result;
  }

  // ==================== 数据检查记录相关 ====================

  Future<int> insertDataInspectionRecord(
    DataInspectionRecordEntity entity,
  ) async {
    return await insert('DataInspectionRecord', entity.toMap(true));
  }

  Future<int> updateDataInspectionRecord(
    DataInspectionRecordEntity entity,
  ) async {
    return await update(
      'DataInspectionRecord',
      entity.toMap(true),
      where: 'uid = ?',
      whereArgs: [entity.uid],
    );
  }

  Future<int> updateDataInspectionRecordName(
    String uid,
    String reportName,
  ) async {
    final db = await database;
    return await db.rawUpdate(
      '''
      UPDATE DataInspectionRecord
      SET inspectionName = ?,
          updateDateTime = ?,
          syncStatus = 0,
          version = version + 1
      WHERE uid = ?
      ''',
      [reportName.trim(), DateTime.now().toIso8601String(), uid],
    );
  }

  Future<bool> updateInspectionStatus(String uid, int status) async {
    debugPrint("更新巡检记录状态: uid=$uid, status=$status");
    final db = await database;
    return await db.rawUpdate(
          '''
          UPDATE DataInspectionRecord 
          SET dataStatus = ?,
              inspectionTime = ?,
              updateDateTime = ?,
              syncStatus = 0,
              version = version + 1
          WHERE uid = ?
          ''',
          [
            status,
            DateTime.now().toIso8601String(),
            DateTime.now().toIso8601String(),
            uid
          ],
        ) >
        0;
  }

  Future<int> deleteDataInspectionRecord(String uid, {String? userCode}) async {
    final db = await database;
    int result = 0;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 记录删除操作
      if (userCode != null) {
        await txn.insert('DataDeletedRecord', {
          'uid': const Uuid().v4(),
          'recordUid': uid,
          'tableName': 'DataInspectionRecord',
          'userCode': userCode,
          'syncStatus': 0,
          'createDateTime': now,
          'updateDateTime': now,
          'isDeleted': 0,
          'version': 1,
        });
      }

      // 执行删除
      result = await txn.delete(
        'DataInspectionRecord',
        where: 'uid = ?',
        whereArgs: [uid],
      );
    });

    return result;
  }

  /// 批量软删除巡检记录
  Future<void> deleteDataInspectionRecords(List<String> uids,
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
            'tableName': 'DataInspectionRecord',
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
          'DataInspectionRecord',
          where: 'uid IN ($placeholders)',
          whereArgs: uids,
        );
      }
    });
  }

  /// 软删除巡检记录及相关数据（事务处理）
  Future<void> deleteInspectionWithTransaction(String inspectionId,
      {String? userCode}) async {
    final db = await database;

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      // 1. 获取所有测试点
      final testPoints = await txn.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId = ? AND isDeleted = 0',
        whereArgs: [inspectionId],
      );

      // 2. 获取所有测试点的测试数据包并软删除
      if (testPoints.isNotEmpty) {
        final pointUids = testPoints.map((p) => p['uid'] as String).toList();
        final pointPlaceholders = List.filled(pointUids.length, '?').join(',');

        // 获取所有数据包
        final packets = await txn.query(
          'DataInspectionPacket',
          columns: ['uid'],
          where:
              'dataInspectionPointUId IN ($pointPlaceholders) AND isDeleted = 0',
          whereArgs: pointUids,
        );

        // 记录并删除所有数据包
        if (packets.isNotEmpty) {
          final packetUids = packets.map((p) => p['uid'] as String).toList();

          if (userCode != null) {
            for (var packetUid in packetUids) {
              await txn.insert('DataDeletedRecord', {
                'uid': const Uuid().v4(),
                'recordUid': packetUid,
                'tableName': 'DataInspectionPacket',
                'userCode': userCode,
                'syncStatus': 0,
                'createDateTime': now,
                'updateDateTime': now,
                'isDeleted': 0,
                'version': 1,
              });
            }
          }

          final packetPlaceholders =
              List.filled(packetUids.length, '?').join(',');
          await txn.delete(
            'DataInspectionPacket',
            where: 'uid IN ($packetPlaceholders)',
            whereArgs: packetUids,
          );
        }

        // 记录并删除所有测试点
        if (userCode != null) {
          for (var pointUid in pointUids) {
            await txn.insert('DataDeletedRecord', {
              'uid': const Uuid().v4(),
              'recordUid': pointUid,
              'tableName': 'DataInspectionPoint',
              'userCode': userCode,
              'syncStatus': 0,
              'createDateTime': now,
              'updateDateTime': now,
              'isDeleted': 0,
              'version': 1,
            });
          }
        }

        await txn.delete(
          'DataInspectionPoint',
          where: 'uid IN ($pointPlaceholders)',
          whereArgs: pointUids,
        );
      }

      // 3. 记录并软删除巡检记录
      if (userCode != null) {
        await txn.insert('DataDeletedRecord', {
          'uid': const Uuid().v4(),
          'recordUid': inspectionId,
          'tableName': 'DataInspectionRecord',
          'userCode': userCode,
          'syncStatus': 0,
          'createDateTime': now,
          'updateDateTime': now,
          'isDeleted': 0,
          'version': 1,
        });
      }

      await txn.delete(
        'DataInspectionRecord',
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    });
  }

  // ==================== 巡检相关辅助方法 ====================

  /// 获取最近一次状态为0的巡检记录（未完成的）
  Future<Map<String, dynamic>?> getLastUnfinishedInspection() async {
    try {
      final maps = await query(
        'DataInspectionRecord',
        where: 'dataStatus = 0 AND (isDeleted IS NULL OR isDeleted = 0)',
        orderBy: 'createDateTime DESC',
        limit: 1,
      );

      if (maps.isNotEmpty) {
        return maps.first;
      }
      return null;
    } catch (e) {
      debugPrint("获取未完成巡检记录失败: $e");
      return null;
    }
  }

  /// 获取巡检的测试点列表
  Future<List<Map<String, dynamic>>?> getTestPointsForInspection(
    String inspectionId,
  ) async {
    try {
      final maps = await query(
        'DataInspectionPoint',
        where:
            'dataInspectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [inspectionId],
        orderBy: 'pointOrder ASC',
      );

      return maps;
    } catch (e) {
      debugPrint("获取测试点失败: $e");
      return null;
    }
  }

  /// 获取测试点的测试数据
  Future<List<Map<String, dynamic>>?> getTestDataForPoint(
    String testPointId,
  ) async {
    try {
      final maps = await query(
        'DataInspectionPacket',
        where:
            'dataInspectionPointUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [testPointId],
        orderBy: 'createDateTime ASC',
      );

      return maps;
    } catch (e) {
      debugPrint("获取测试数据失败: $e");
      return null;
    }
  }

  /// 更新巡检信息（基础方法）
  Future<int> updateInspection(
    String inspectionId,
    Map<String, dynamic> data,
  ) async {
    try {
      data['updateDateTime'] = DateTime.now().toIso8601String();
      return await update(
        'DataInspectionRecord',
        data,
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    } catch (e) {
      debugPrint("更新巡检信息失败: $e");
      throw Exception("更新巡检信息失败: $e");
    }
  }

  /// 归档旧的巡检记录
  Future<int> archiveOldInspectionRecords({
    int days = 90,
    bool hardDelete = false,
  }) async {
    final db = await database;
    final cutoffDate = DateTime.now().subtract(Duration(days: days));
    final cutoffTime = cutoffDate.toIso8601String();

    if (hardDelete) {
      final records = await db.query(
        'DataInspectionRecord',
        columns: ['uid'],
        where: 'inspectionTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );

      int deletedCount = 0;
      for (var record in records) {
        final uid = record['uid'] as String;
        await _hardDeleteInspectionRecord(uid);
        deletedCount++;
      }

      return deletedCount;
    } else {
      return await db.delete(
        'DataInspectionRecord',
        where: 'inspectionTime < ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [cutoffTime],
      );
    }
  }

  /// 硬删除巡检记录及其关联数据
  Future<void> _hardDeleteInspectionRecord(String inspectionId) async {
    final db = await database;

    await db.transaction((txn) async {
      final testPoints = await txn.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      if (testPoints.isNotEmpty) {
        final pointUids = testPoints.map((p) => p['uid']).toList();
        final placeholders = List.filled(pointUids.length, '?').join(',');
        await txn.delete(
          'DataInspectionPacket',
          where: 'dataInspectionPointUId IN ($placeholders)',
          whereArgs: pointUids,
        );
      }

      await txn.delete(
        'DataInspectionPoint',
        where: 'dataInspectionRecordUId = ?',
        whereArgs: [inspectionId],
      );

      await txn.delete(
        'DataInspectionRecord',
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    });
  }

  /// 优化：批量查询指定 UIDs 的巡检记录
  Future<List<DataInspectionRecordEntity>> getInspectionRecordsByUids(
      List<String> uids,
      {bool loadPoints = true}) async {
    if (uids.isEmpty) return [];

    final db = await database;
    final placeholders = List.filled(uids.length, '?').join(',');

    final recordMaps = await db.query(
      'DataInspectionRecord',
      where: 'uid IN ($placeholders)',
      whereArgs: uids,
    );

    final records =
        recordMaps.map((m) => DataInspectionRecordEntity.fromMap(m)).toList();

    if (loadPoints && records.isNotEmpty) {
      await _batchLoadInspectionPointsAndPackets(records);
    }

    return records;
  }

  /// 标记巡检记录为已同步
  Future<int> markInspectionRecordAsSynced(
    String uid,
    String? serverupdateDateTime,
  ) async {
    await update(
      'DataInspectionRecord',
      {
        'syncStatus': 1,
        'updateDateTime': DateTime.now().toIso8601String(),
      },
      where: 'uid = ?',
      whereArgs: [uid],
    );
    return 0;
  }

  /// 修改：从服务器同步一批巡检数据到本地
  Future<void> syncInspectionRecordsFromServer(
      List<DataInspectionRecordEntity> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (var record in records) {
        await _syncSingleInspectionRecordWithTxn(
            txn, record, record.points ?? []);
      }
    });
  }

  Future<void> _syncSingleInspectionRecordWithTxn(
      Transaction txn,
      DataInspectionRecordEntity record,
      List<DataInspectionPointEntity> points) async {
    final existing = await txn.query('DataInspectionRecord',
        where: 'uid = ?', whereArgs: [record.uid]);
    final recordMap = record.toMap(true)..['syncStatus'] = 1;

    if (existing.isNotEmpty) {
      await txn.update('DataInspectionRecord', recordMap,
          where: 'uid = ?', whereArgs: [record.uid]);
      final oldPoints = await txn.query('DataInspectionPoint',
          columns: ['uid'],
          where: 'dataInspectionRecordUId = ?',
          whereArgs: [record.uid]);
      if (oldPoints.isNotEmpty) {
        final pointUids = oldPoints.map((p) => p['uid']).toList();
        final placeholders = List.filled(pointUids.length, '?').join(',');
        await txn.delete('DataInspectionPacket',
            where: 'dataInspectionPointUId IN ($placeholders)',
            whereArgs: pointUids);
      }
      await txn.delete('DataInspectionPoint',
          where: 'dataInspectionRecordUId = ?', whereArgs: [record.uid]);
    } else {
      await txn.insert('DataInspectionRecord', recordMap);
    }

    for (var point in points) {
      await txn.insert('DataInspectionPoint', point.toMap(true));
      if (point.packets != null) {
        for (var packet in point.packets!) {
          await txn.insert('DataInspectionPacket', packet.toMap(true));
        }
      }
    }
  }

  /// 从服务器同步巡检数据到本地（覆盖策略）
  Future<void> syncInspectionRecordFromServer(
    DataInspectionRecordEntity record,
    List<DataInspectionPointEntity> points,
  ) async {
    final db = await database;

    await db.transaction((txn) async {
      // 检查本地是否存在
      final existing = await txn.query(
        'DataInspectionRecord',
        where: 'uid = ?',
        whereArgs: [record.uid],
      );

      if (existing.isNotEmpty) {
        // 更新记录
        await txn.update(
          'DataInspectionRecord',
          {
            ...record.toMap(true),
            'syncStatus': 1,
            'updateDateTime': DateTime.now().toIso8601String(),
          },
          where: 'uid = ?',
          whereArgs: [record.uid],
        );

        // 删除旧的关联数据
        final oldPoints = await txn.query(
          'DataInspectionPoint',
          columns: ['uid'],
          where: 'dataInspectionRecordUId = ?',
          whereArgs: [record.uid],
        );

        if (oldPoints.isNotEmpty) {
          final pointUids = oldPoints.map((p) => p['uid']).toList();
          final placeholders = List.filled(pointUids.length, '?').join(',');
          await txn.delete(
            'DataInspectionPacket',
            where: 'dataInspectionPointUId IN ($placeholders)',
            whereArgs: pointUids,
          );
        }

        await txn.delete(
          'DataInspectionPoint',
          where: 'dataInspectionRecordUId = ?',
          whereArgs: [record.uid],
        );
      } else {
        // 插入新记录
        await txn.insert('DataInspectionRecord', {
          ...record.toMap(true),
          'syncStatus': 1,
          'updateDateTime': DateTime.now().toIso8601String(),
        });
      }

      // 插入新的 points 和 packets
      for (var point in points) {
        await txn.insert('DataInspectionPoint', point.toMap(true));

        if (point.packets != null) {
          for (var packet in point.packets!) {
            await txn.insert('DataInspectionPacket', packet.toMap(true));
          }
        }
      }
    });
  }

  /// 处理服务器端删除的巡检记录（本地也标记删除）
  Future<void> syncDeletedInspectionRecords(List<String> deletedUids) async {
    if (deletedUids.isEmpty) return;

    final db = await database;
    await db.transaction((txn) async {
      final placeholders = List.filled(deletedUids.length, '?').join(',');
      final pointRows = await txn.query(
        'DataInspectionPoint',
        columns: ['uid'],
        where: 'dataInspectionRecordUId IN ($placeholders)',
        whereArgs: deletedUids,
      );
      final pointUids = pointRows
          .map((row) => row['uid']?.toString() ?? '')
          .where((uid) => uid.isNotEmpty)
          .toList();
      if (pointUids.isNotEmpty) {
        final pointPlaceholders = List.filled(pointUids.length, '?').join(',');
        await txn.delete(
          'DataInspectionPacket',
          where: 'dataInspectionPointUId IN ($pointPlaceholders)',
          whereArgs: pointUids,
        );
      }
      await txn.delete(
        'DataInspectionPoint',
        where: 'dataInspectionRecordUId IN ($placeholders)',
        whereArgs: deletedUids,
      );
      await txn.delete(
        'DataInspectionRecord',
        where: 'uid IN ($placeholders)', // uid IN (?,?,?)
        whereArgs: deletedUids, // ['id1', 'id2', 'id3']
      );
    });
  }
}
