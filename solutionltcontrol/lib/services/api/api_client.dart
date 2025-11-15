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

/// 一个模拟的 API 客户端实现，您需要替换为真实的 HTTP 请求
class MockApiClient implements ApiClient {
  @override
  Future<void> uploadCollectionRecords(
      List<DataCollectionRecordEntity> records) async {
    if (records.isEmpty) return;
    debugPrint('[ApiClient] Uploading ${records.length} collection records.');
    await Future.delayed(const Duration(milliseconds: 400));
  }

  @override
  Future<void> uploadInspectionRecords(
      List<DataInspectionRecordEntity> records) async {
    if (records.isEmpty) return;
    debugPrint('[ApiClient] Uploading ${records.length} inspection records.');
    await Future.delayed(const Duration(milliseconds: 400));
  }

  @override
  Future<void> uploadRawCollectionRecords(
      List<RawDataCollectionRecordEntity> records) async {
    if (records.isEmpty) return;
    debugPrint(
        '[ApiClient] Uploading ${records.length} raw collection records.');
    await Future.delayed(const Duration(milliseconds: 400));
  }

  @override
  Future<void> notifyDeletions(List<String> uids) async {
    if (uids.isEmpty) return;
    debugPrint('[ApiClient] Notifying server of ${uids.length} deletions.');
    await Future.delayed(const Duration(milliseconds: 200));
  }

  @override
  Future<SyncPage<DataCollectionRecordEntity>> fetchCollectionUpdates(
      String? lastSyncTimestamp, int page, int pageSize) async {
    debugPrint('[ApiClient] Fetching Collection Records page $page...');
    await Future.delayed(const Duration(milliseconds: 500));
    // 真实场景: GET /api/sync/collections?since={...}&page=$page&pageSize=$pageSize
    return SyncPage(
        records: [],
        hasNextPage: false,
        serverTimestamp: DateTime.now().toUtc().toIso8601String());
  }

  @override
  Future<SyncPage<DataInspectionRecordEntity>> fetchInspectionUpdates(
      String? lastSyncTimestamp, int page, int pageSize) async {
    debugPrint('[ApiClient] Fetching Inspection Records page $page...');
    await Future.delayed(const Duration(milliseconds: 500));
    return SyncPage(
        records: [],
        hasNextPage: false,
        serverTimestamp: DateTime.now().toUtc().toIso8601String());
  }

  @override
  Future<SyncPage<RawDataCollectionRecordEntity>> fetchRawCollectionUpdates(
      String? lastSyncTimestamp, int page, int pageSize) async {
    debugPrint('[ApiClient] Fetching Raw Collection Records page $page...');
    await Future.delayed(const Duration(milliseconds: 500));
    return SyncPage(
        records: [],
        hasNextPage: false,
        serverTimestamp: DateTime.now().toUtc().toIso8601String());
  }

  @override
  Future<SyncPage<String>> fetchDeletedRecordUids(
      String? lastSyncTimestamp, int page, int pageSize) async {
    debugPrint('[ApiClient] Fetching Deleted UIDs page $page...');
    await Future.delayed(const Duration(milliseconds: 300));
    return SyncPage(
        records: [],
        hasNextPage: false,
        serverTimestamp: DateTime.now().toUtc().toIso8601String());
  }
}
