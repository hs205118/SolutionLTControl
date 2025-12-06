// lib/services/database/daos/raw_data_collection_dao.dart
import 'package:flutter/widgets.dart';
import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_collection_record_entity.dart';
import 'package:sqflite/sqflite.dart';
import '../../../data/entity/raw_data_collection_packet_entity.dart';
import '../../../data/entity/raw_data_collection_record_entity.dart';
import '../../api/upload_response.dart';
import 'database_base.dart';
import 'query_helper.dart';

/// DAO for RawDataCollectionRecord and RawDataCollectionPacket tables
class DataCollectionDao with QueryBuilderMixin {
  final DatabaseBase _base;

  DataCollectionDao(this._base);

  Future<Database> get database => _base.database;

  /// 获取需要上传的数据采集记录（syncStatus = 0 且已完成的）
  /// 获取需要上传的数据采集记录（包含 packets，一次查询完成）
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
}
