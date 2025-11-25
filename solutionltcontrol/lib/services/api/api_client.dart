import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';

import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../data/entity/raw_data_collection_record_entity.dart';
import 'package:flutter/foundation.dart';

/// 通用分页响应模型
class SyncPage<T> {
  final List<T> records;
  final bool hasNextPage;
  final String serverTimestamp;

  SyncPage({
    required this.records,
    required this.hasNextPage,
    required this.serverTimestamp,
  });
}

/// API 客户端接口，定义了与服务器通信的所有契约
abstract class ApiClient {
  ///上传采集数据包并返回服务器成功的数据
  Future<List<String>> uploadCollectionPackets(
      List<DataCollectionPacketEntity> records);

  // --- 上传 ---
  Future<void> uploadCollectionRecords(
      List<DataCollectionRecordEntity> records);
  Future<void> uploadInspectionRecords(
      List<DataInspectionRecordEntity> records);
  Future<void> uploadRawCollectionRecords(
      List<RawDataCollectionRecordEntity> records);
  Future<void> notifyDeletions(List<String> uids);

  // --- 下载 ---
  Future<SyncPage<DataCollectionRecordEntity>> fetchCollectionUpdates(
      String? lastSyncTimestamp, int page, int pageSize);
  Future<SyncPage<DataInspectionRecordEntity>> fetchInspectionUpdates(
      String? lastSyncTimestamp, int page, int pageSize);
  Future<SyncPage<RawDataCollectionRecordEntity>> fetchRawCollectionUpdates(
      String? lastSyncTimestamp, int page, int pageSize);
  Future<SyncPage<String>> fetchDeletedRecordUids(
      String? lastSyncTimestamp, int page, int pageSize);
}
