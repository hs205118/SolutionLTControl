import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_collection_record_entity.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';

import 'database_base.dart';
import 'query_helper.dart';

mixin DataCollectionDaoMixin on DatabaseBase implements QueryBuilderMixin {
  /// 分页获取未同步的数据采集记录（排除指定 UIDs）
  Future<List<DataCollectionRecordEntity>> getUnsyncedCollectionRecordsPaged(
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
    String? userName,
  ) async {
    final db = await database;

    // 1. 构建查询条件
    final userCondition = buildUserNameCondition(userName, bSync: true);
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
}
