// lib/services/database/daos/raw_data_collection_dao.dart
import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';
import '../../../data/entity/raw_data_collection_packet_entity.dart';
import '../../../data/entity/raw_data_collection_record_entity.dart';
import '../../api/upload_response.dart';
import 'database_base.dart';
import 'query_helper.dart';

/// DAO for RawDataCollectionRecord and RawDataCollectionPacket tables
class RawDataCollectionDao with QueryBuilderMixin {
  final DatabaseBase _base;

  RawDataCollectionDao(this._base);

  Future<Database> get database => _base.database;

  /// 获取需要上传的原始数据采集记录（包含 packets，一次查询完成）
  Future<List<RawDataCollectionRecordEntity>> getUnsyncedRawCollectionRecords(
    String? userName,
  ) async {
    final db = await database;

    final userCondition = buildUserNameCondition(userName);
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
}
