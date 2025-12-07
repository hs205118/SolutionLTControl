import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_point_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:solutionltcontrol/services/database/daos/database_base.dart';
import 'package:solutionltcontrol/services/database/daos/query_helper.dart';

mixin DataInspectionDaoMixin on DatabaseBase implements QueryBuilderMixin {
  /// 分页获取未同步的巡检记录
  Future<List<DataInspectionRecordEntity>> getUnsyncedInspectionRecordsPaged(
    String? userName, {
    required int page,
    required int pageSize,
    List<String> excludeUids = const [],
  }) async {
    if (userName == null || userName == "") {
      return [];
    }
    final db = await database;

    final userCondition = buildUserNameCondition(userName);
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
    String? userName,
  ) async {
    final db = await database;

    final userCondition = buildUserNameCondition(userName, bSync: true);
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
}
