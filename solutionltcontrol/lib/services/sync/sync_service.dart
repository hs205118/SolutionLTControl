import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_client.dart';
import '../database/app_database.dart';

/// 为每个数据类型定义一个唯一的键，用于存储其最后同步时间
enum SyncDataType {
  collection,
  inspection,
  rawCollection,
  deletedUids,
}

class SyncService extends ChangeNotifier {
  final AppDatabase _db;
  final ApiClient _apiClient;
  final String? _userName;

  bool _isSyncing = false;
  String _syncMessage = '等待同步';
  Timer? _periodicSyncTimer;

  bool get isSyncing => _isSyncing;
  String get syncMessage => _syncMessage;

  SyncService({
    required AppDatabase database,
    required ApiClient apiClient,
    required String? userName,
  })  : _db = database,
        _apiClient = apiClient,
        _userName = userName {
    _startPeriodicSync();
  }

  @override
  void dispose() {
    _periodicSyncTimer?.cancel();
    super.dispose();
  }

  void _startPeriodicSync() {
    // 每30分钟执行一次
    _periodicSyncTimer = Timer.periodic(const Duration(minutes: 30), (timer) {
      debugPrint("[SyncService] Periodic sync triggered.");
      if (!isSyncing) {
        syncAll();
      }
    });
  }

  Future<String?> _getLastSyncTimestamp(SyncDataType type) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('${type.name}_last_sync_ts_$_userName');
  }

  Future<void> _saveLastSyncTimestamp(
      SyncDataType type, String serverTimestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        '${type.name}_last_sync_ts_$_userName', serverTimestamp);
  }

  void _updateStatus(String message) {
    _syncMessage = message;
    notifyListeners();
  }

  /// 主协调方法：执行完整的双向同步
  Future<void> syncAll() async {
    if (_isSyncing) {
      debugPrint('[SyncService] Sync already in progress.');
      return;
    }

    _isSyncing = true;
    _updateStatus('开始同步...');

    try {
      await uploadChanges();
      await _downloadChanges();
      _updateStatus('同步完成');
    } catch (e) {
      debugPrint('[SyncService] Sync failed! Error: $e');
      _updateStatus('同步失败: $e');
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// 在后台执行上传，不改变全局 isSyncing 状态
  Future<void> uploadChangesInBackground() async {
    try {
      await uploadChanges();
      debugPrint("[SyncService] Background upload completed successfully.");
    } catch (e) {
      debugPrint("[SyncService] Background upload failed: $e");
    }
  }

  /// 上传所有本地变更
  Future<void> uploadChanges() async {
    _updateStatus('正在上传本地变更...');

    final unsyncedCollections =
        await _db.getUnsyncedCollectionRecords(_userName);
    if (unsyncedCollections.isNotEmpty) {
      await _apiClient.uploadCollectionRecords(unsyncedCollections);
      for (var r in unsyncedCollections) {
        await _db.markCollectionRecordAsSynced(r.uid, null);
      }
    }

    final unsyncedInspections =
        await _db.getUnsyncedInspectionRecords(_userName);
    if (unsyncedInspections.isNotEmpty) {
      await _apiClient.uploadInspectionRecords(unsyncedInspections);
      for (var r in unsyncedInspections) {
        await _db.markInspectionRecordAsSynced(r.uid, null);
      }
    }

    final unsyncedRaw = await _db.getUnsyncedRawCollectionRecords(_userName);
    if (unsyncedRaw.isNotEmpty) {
      await _apiClient.uploadRawCollectionRecords(unsyncedRaw);
      for (var r in unsyncedRaw) {
        await _db.markRawCollectionRecordAsSynced(r.uid, null);
      }
    }

    final deletedUids = await _db.getUnsyncedDeletedRecordUids(_userName);
    if (deletedUids.isNotEmpty) {
      await _apiClient.notifyDeletions(deletedUids);
      await _db.markRecordsAsSynced(deletedUids);
    }
  }

  /// 下载所有服务器变更
  Future<void> _downloadChanges() async {
    _updateStatus('正在从服务器获取更新...');

    try {
      await _downloadPaginatedData(
        dataType: SyncDataType.collection,
        fetchPage: (ts, page, size) =>
            _apiClient.fetchCollectionUpdates(ts, page, size),
        processChunk: (records) => _db.syncCollectionRecordsFromServer(records),
      );
    } catch (e) {
      _updateStatus('同步采集记录失败: $e');
    }

    try {
      await _downloadPaginatedData(
        dataType: SyncDataType.inspection,
        fetchPage: (ts, page, size) =>
            _apiClient.fetchInspectionUpdates(ts, page, size),
        processChunk: (records) => _db.syncInspectionRecordsFromServer(records),
      );
    } catch (e) {
      _updateStatus('同步巡检记录失败: $e');
    }

    try {
      await _downloadPaginatedData(
        dataType: SyncDataType.rawCollection,
        fetchPage: (ts, page, size) =>
            _apiClient.fetchRawCollectionUpdates(ts, page, size),
        processChunk: (records) =>
            _db.syncRawCollectionRecordsFromServer(records),
      );
    } catch (e) {
      _updateStatus('同步原始数据失败: $e');
    }

    try {
      await _downloadPaginatedData(
        dataType: SyncDataType.deletedUids,
        fetchPage: (ts, page, size) =>
            _apiClient.fetchDeletedRecordUids(ts, page, size),
        processChunk: (uids) => _db.syncDeletedRecords(uids),
      );
    } catch (e) {
      _updateStatus('同步删除记录失败: $e');
    }
  }

  /// 通用的分页下载处理器
  Future<void> _downloadPaginatedData<T>({
    required SyncDataType dataType,
    required Future<SyncPage<T>> Function(
            String? timestamp, int page, int pageSize)
        fetchPage,
    required Future<void> Function(List<T> chunk) processChunk,
  }) async {
    _updateStatus('正在同步 ${dataType.name}...');

    final lastSyncTimestamp = await _getLastSyncTimestamp(dataType);
    int currentPage = 0;
    const int pageSize = 50;
    bool hasMorePages = true;
    String? finalServerTimestamp;

    while (hasMorePages) {
      final pageData =
          await fetchPage(lastSyncTimestamp, currentPage, pageSize);

      if (pageData.records.isNotEmpty) {
        await processChunk(pageData.records);
      }

      hasMorePages = pageData.hasNextPage;
      finalServerTimestamp = pageData.serverTimestamp;
      currentPage++;
    }

    if (finalServerTimestamp != null) {
      await _saveLastSyncTimestamp(dataType, finalServerTimestamp);
    }
  }
}
