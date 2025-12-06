// lib/services/database/daos/raw_data_collection_dao.dart
import 'package:flutter/widgets.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_point_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';
import 'package:sqflite/sqflite.dart';
import '../../../data/entity/raw_data_collection_packet_entity.dart';
import '../../../data/entity/raw_data_collection_record_entity.dart';
import '../../api/upload_response.dart';
import 'database_base.dart';
import 'query_helper.dart';

/// DAO for RawDataCollectionRecord and RawDataCollectionPacket tables
class DataInspectionDao with QueryBuilderMixin {
  final DatabaseBase _base;

  DataInspectionDao(this._base);

  Future<Database> get database => _base.database;

  /// 获取需要上传的巡检记录（包含 points 和 packets，三级关联，两次查询完成）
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
}
