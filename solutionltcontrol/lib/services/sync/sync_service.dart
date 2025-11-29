import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:solutionltcontrol/services/api/paged_response.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';

import '../../config/user_aware_provider.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../data/entity/raw_data_collection_record_entity.dart';
import '../api/api_client_http.dart';
import '../database/app_database.dart';

/// 同步结果
class SyncResult {
  final bool success;
  final String message;
  final int uploadCount;
  final int downloadCount;
  final DateTime? syncTime;

  SyncResult({
    required this.success,
    required this.message,
    this.uploadCount = 0,
    this.downloadCount = 0,
    this.syncTime,
  });
}

class SyncService extends UserAwareProvider {
  Timer? _syncTimer;
  bool _isSyncing = false;
  bool _hasPendingSync = false;
  final AppDatabase _db = AppDatabase();
  late final ApiClientHttp _apiClient;
  final UserProvider _userProvider;

  // 新增：同步状态和进度
  String _syncStatus = '就绪';
  double _syncProgress = 0.0;

  SyncService(this._userProvider) {
    _apiClient = ApiClientHttp(_userProvider);
  }

  // 公开访问数据库（供页面使用）
  AppDatabase get db => _db;

  // 同步状态和进度的 getter
  String get syncStatus => _syncStatus;
  double get syncProgress => _syncProgress;
  bool get isSyncing => _isSyncing;
  bool get hasPendingSync => _hasPendingSync;

  /// 更新同步状态
  void _updateStatus(String status, double progress) {
    _syncStatus = status;
    _syncProgress = progress;
    notifyListeners();
  }

  @override
  Future<void> onUserChanged() async {
    _syncTimer?.cancel();
    _syncTimer = null;

    if (_userProvider.isLoggedIn) {
      debugPrint('[SyncService] 用户已登录，启动同步服务');
      await performSync();

      _syncTimer = Timer.periodic(
        const Duration(minutes: 10),
        (_) => performSync(),
      );
    } else {
      debugPrint('[SyncService] 用户已登出，停止同步服务');
    }
  }

  /// 执行同步操作
  Future<void> performSync() async {
    if (_isSyncing) {
      _hasPendingSync = true;
      debugPrint('[SyncService] 同步正在进行中，标记待处理同步请求');
      return;
    }

    _isSyncing = true;
    _hasPendingSync = false;
    _updateStatus('同步开始...', 0.0);

    try {
      debugPrint('[SyncService] 开始执行同步...');
      final startTime = DateTime.now();

      // 1. 上传本地数据到服务器
      _updateStatus('正在上传...', 0.1);
      await _uploadLocalData();

      // 2. 从服务器下载数据
      _updateStatus('正在下载...', 0.5);
      await _downloadServerData();

      // 3. 同步删除记录
      _updateStatus('同步删除记录...', 0.9);
      await _syncDeletions();

      final duration = DateTime.now().difference(startTime);
      _updateStatus('同步完成', 1.0);
      debugPrint('[SyncService] 同步完成，耗时: ${duration.inSeconds}秒');

      if (_hasPendingSync) {
        debugPrint('[SyncService] 检测到待处理的同步请求，再次执行同步');
        _isSyncing = false;
        await performSync();
      }
    } catch (e) {
      _updateStatus('同步失败: $e', 0.0);
      debugPrint('[SyncService] 同步失败: $e');
    } finally {
      _isSyncing = false;
    }
  }

  /// 执行完整同步（供UI调用）
  Future<SyncResult> performFullSync({
    bool showProgress = false,
    Function(String)? onProgress,
  }) async {
    final startTime = DateTime.now();
    int uploadCount = 0;
    int downloadCount = 0;

    try {
      if (showProgress) {
        onProgress?.call('开始同步...');
      }

      // 上传
      if (showProgress) {
        onProgress?.call('正在上传数据...');
      }
      final uploadResult = await syncUploadToServer(
        showProgress: showProgress,
        onProgress: onProgress,
      );
      uploadCount = uploadResult.uploadCount;

      // 下载
      if (showProgress) {
        onProgress?.call('正在下载数据...');
      }
      final downloadResult = await syncDownloadFromServer(
        showProgress: showProgress,
        onProgress: onProgress,
      );
      downloadCount = downloadResult.downloadCount;

      return SyncResult(
        success: true,
        message: '同步完成：上传 $uploadCount 条，下载 $downloadCount 条',
        uploadCount: uploadCount,
        downloadCount: downloadCount,
        syncTime: startTime,
      );
    } catch (e) {
      return SyncResult(
        success: false,
        message: '同步失败: $e',
        uploadCount: uploadCount,
        downloadCount: downloadCount,
        syncTime: startTime,
      );
    }
  }

  /// 仅上传到服务器
  Future<SyncResult> syncUploadToServer({
    bool showProgress = false,
    Function(String)? onProgress,
  }) async {
    int totalUploaded = 0;

    try {
      if (showProgress) {
        onProgress?.call('正在上传数据采集记录...');
      }

      // 上传数据采集记录
      final collectionRecords =
          await _db.getUnsyncedCollectionRecords(_userProvider.userCode);
      if (collectionRecords.isNotEmpty) {
        final response =
            await _apiClient.uploadCollectionRecords(collectionRecords);
        if (response.success) {
          for (final uid in response.successIds) {
            await _db.markCollectionRecordAsSynced(uid, null);
          }
          totalUploaded += response.successCount;
        }
      }

      if (showProgress) {
        onProgress?.call('正在上传原始数据采集记录...');
      }

      // 上传原始数据采集记录
      final rawRecords =
          await _db.getUnsyncedRawCollectionRecords(_userProvider.userCode);
      if (rawRecords.isNotEmpty) {
        final response =
            await _apiClient.uploadRawCollectionRecords(rawRecords);
        if (response.success) {
          for (final uid in response.successIds) {
            await _db.markRawCollectionRecordAsSynced(uid, null);
          }
          totalUploaded += response.successCount;
        }
      }

      if (showProgress) {
        onProgress?.call('正在上传巡检记录...');
      }

      // 上传巡检记录
      final inspectionRecords =
          await _db.getUnsyncedInspectionRecords(_userProvider.userCode);
      if (inspectionRecords.isNotEmpty) {
        final response =
            await _apiClient.uploadInspectionRecords(inspectionRecords);
        if (response.success) {
          for (final uid in response.successIds) {
            await _db.markInspectionRecordAsSynced(uid, null);
          }
          totalUploaded += response.successCount;
        }
      }

      return SyncResult(
        success: true,
        message: '上传完成：共 $totalUploaded 条记录',
        uploadCount: totalUploaded,
        syncTime: DateTime.now(),
      );
    } catch (e) {
      return SyncResult(
        success: false,
        message: '上传失败: $e',
        uploadCount: totalUploaded,
      );
    }
  }

  /// 仅从服务器下载
  Future<SyncResult> syncDownloadFromServer({
    bool showProgress = false,
    Function(String)? onProgress,
  }) async {
    int totalDownloaded = 0;

    try {
      if (showProgress) {
        onProgress?.call('正在下载数据采集记录...');
      }

      // 下载数据采集记录
      await _downloadTable<DataCollectionRecordEntity>(
        tableName: 'DataCollectionRecord',
        downloadRecords: (lastSyncTime, page, pageSize) =>
            _apiClient.downloadCollectionRecords(
          lastSyncTime: lastSyncTime,
          page: page,
          pageSize: pageSize,
        ),
        saveRecords: (records) async {
          await _db.syncCollectionRecordsFromServer(records);
          totalDownloaded += records.length;
        },
      );

      if (showProgress) {
        onProgress?.call('正在下载原始数据采集记录...');
      }

      // 下载原始数据采集记录
      await _downloadTable<RawDataCollectionRecordEntity>(
        tableName: 'RawDataCollectionRecord',
        downloadRecords: (lastSyncTime, page, pageSize) =>
            _apiClient.downloadRawCollectionRecords(
          lastSyncTime: lastSyncTime,
          page: page,
          pageSize: pageSize,
        ),
        saveRecords: (records) async {
          await _db.syncRawCollectionRecordsFromServer(records);
          totalDownloaded += records.length;
        },
      );

      if (showProgress) {
        onProgress?.call('正在下载巡检记录...');
      }

      // 下载巡检记录
      await _downloadTable<DataInspectionRecordEntity>(
        tableName: 'DataInspectionRecord',
        downloadRecords: (lastSyncTime, page, pageSize) =>
            _apiClient.downloadInspectionRecords(
          lastSyncTime: lastSyncTime,
          page: page,
          pageSize: pageSize,
        ),
        saveRecords: (records) async {
          await _db.syncInspectionRecordsFromServer(records);
          totalDownloaded += records.length;
        },
      );

      return SyncResult(
        success: true,
        message: '下载完成：共 $totalDownloaded 条记录',
        downloadCount: totalDownloaded,
        syncTime: DateTime.now(),
      );
    } catch (e) {
      return SyncResult(
        success: false,
        message: '下载失败: $e',
        downloadCount: totalDownloaded,
      );
    }
  }

  /// 获取同步摘要
  Future<List<SyncSummary>> getSyncSummary() async {
    return await _db.getSyncSummary(_userProvider.userCode);
  }

  /// 获取同步统计
  Future<Map<String, dynamic>> getSyncStats() async {
    return await _db.getSyncStats();
  }

  // ...existing code... (保留原有的私有方法)

  /// 上传本地数据到服务器
  Future<void> _uploadLocalData() async {
    try {
      debugPrint('[SyncService] 开始上传本地数据...');

      await _uploadTable<DataCollectionRecordEntity>(
        tableName: 'DataCollectionRecord',
        getUnsyncedRecords: () =>
            _db.getUnsyncedCollectionRecords(_userProvider.userCode),
        uploadRecords: (records) => _apiClient.uploadCollectionRecords(records),
        markAsSynced: (uid, serverTime) =>
            _db.markCollectionRecordAsSynced(uid, serverTime),
      );

      await _uploadTable<RawDataCollectionRecordEntity>(
        tableName: 'RawDataCollectionRecord',
        getUnsyncedRecords: () =>
            _db.getUnsyncedRawCollectionRecords(_userProvider.userCode),
        uploadRecords: (records) =>
            _apiClient.uploadRawCollectionRecords(records),
        markAsSynced: (uid, serverTime) =>
            _db.markRawCollectionRecordAsSynced(uid, serverTime),
      );

      await _uploadTable<DataInspectionRecordEntity>(
        tableName: 'DataInspectionRecord',
        getUnsyncedRecords: () =>
            _db.getUnsyncedInspectionRecords(_userProvider.userCode),
        uploadRecords: (records) => _apiClient.uploadInspectionRecords(records),
        markAsSynced: (uid, serverTime) =>
            _db.markInspectionRecordAsSynced(uid, serverTime),
      );

      debugPrint('[SyncService] 本地数据上传完成');
    } catch (e) {
      debugPrint('[SyncService] 上传本地数据失败: $e');
    }
  }

  /// 通用上传表数据的模板方法
  Future<void> _uploadTable<T>({
    required String tableName,
    required Future<List<T>> Function() getUnsyncedRecords,
    required Future<dynamic> Function(List<T>) uploadRecords,
    required Future<int> Function(String uid, String? serverTime) markAsSynced,
  }) async {
    try {
      while (true) {
        final records = await getUnsyncedRecords();
        if (records.isEmpty) {
          debugPrint('[SyncService] $tableName: 无待上传数据');
          return;
        }
        debugPrint('[SyncService] $tableName: 开始上传 ${records.length} 条记录');
        final response = await uploadRecords(records);
        if (response is UploadResponse && response.success) {
          for (final uid in response.successRecordUIds) {
            await markAsSynced(uid, null);
          }
          debugPrint(
              '[SyncService] $tableName: 批次上传成功 ${response.successCount} 条');
        }
      }
    } catch (e) {
      debugPrint('[SyncService] $tableName 上传失败: $e');
    }
  }

  /// 从服务器下载数据
  Future<void> _downloadServerData() async {
    try {
      debugPrint('[SyncService] 开始从服务器下载数据...');

      await _downloadTable<DataCollectionRecordEntity>(
        tableName: 'DataCollectionRecord',
        downloadRecords: (lastSyncTime, page, pageSize) =>
            _apiClient.downloadCollectionRecords(
          lastSyncTime: lastSyncTime,
          page: page,
          pageSize: pageSize,
        ),
        saveRecords: (records) => _db.syncCollectionRecordsFromServer(records),
      );

      await _downloadTable<RawDataCollectionRecordEntity>(
        tableName: 'RawDataCollectionRecord',
        downloadRecords: (lastSyncTime, page, pageSize) =>
            _apiClient.downloadRawCollectionRecords(
          lastSyncTime: lastSyncTime,
          page: page,
          pageSize: pageSize,
        ),
        saveRecords: (records) =>
            _db.syncRawCollectionRecordsFromServer(records),
      );

      await _downloadTable<DataInspectionRecordEntity>(
        tableName: 'DataInspectionRecord',
        downloadRecords: (lastSyncTime, page, pageSize) =>
            _apiClient.downloadInspectionRecords(
          lastSyncTime: lastSyncTime,
          page: page,
          pageSize: pageSize,
        ),
        saveRecords: (records) => _db.syncInspectionRecordsFromServer(records),
      );

      debugPrint('[SyncService] 服务器数据下载完成');
    } catch (e) {
      debugPrint('[SyncService] 下载服务器数据失败: $e');
    }
  }

  /// 通用下载表数据的模板方法
  Future<void> _downloadTable<T>({
    required String tableName,
    required Future<dynamic> Function(
            String? lastSyncTime, int page, int pageSize)
        downloadRecords,
    required Future<void> Function(List<T>) saveRecords,
  }) async {
    try {
      var lastSyncTime = await _db.getLastSyncTime(tableName, 'Download');

      int page = 0;
      const pageSize = 100;
      int totalDownloaded = 0;

      while (true) {
        debugPrint('[SyncService] $tableName: 下载第 ${page + 1} 页');

        final response = await downloadRecords(
          lastSyncTime?.toIso8601String(),
          page,
          pageSize,
        );

        if (response is! PagedResponse<T> || !response.success) {
          debugPrint('[SyncService] $tableName: 下载失败');
          break;
        }

        if (response.records.isEmpty) {
          debugPrint('[SyncService] $tableName: 无更多数据');
          break;
        }

        await saveRecords(response.records);
        totalDownloaded += response.records.length;

        if (response.records.isNotEmpty) {
          final lastRecord = response.records.last;
          DateTime? recordTime;

          if (lastRecord is DataCollectionRecordEntity) {
            recordTime = lastRecord.updateDateTime;
          } else if (lastRecord is RawDataCollectionRecordEntity) {
            recordTime = lastRecord.updateDateTime;
          } else if (lastRecord is DataInspectionRecordEntity) {
            recordTime = lastRecord.updateDateTime;
          }

          if (recordTime != null) {
            await _db.updateSyncVersion(
              tableName: tableName,
              syncType: 'Download',
              syncTime: recordTime,
              recordCount: totalDownloaded,
              userName: _userProvider.userCode,
            );
            lastSyncTime = recordTime;
          }
        }

        debugPrint(
            '[SyncService] $tableName: 已下载 ${response.records.length} 条记录');

        if (!response.hasMore) {
          break;
        }

        page++;
      }

      debugPrint('[SyncService] $tableName: 下载完成，共 $totalDownloaded 条');
    } catch (e) {
      debugPrint('[SyncService] $tableName 下载失败: $e');
    }
  }

  /// 同步删除记录
  Future<void> _syncDeletions() async {
    try {
      debugPrint('[SyncService] 开始同步删除记录...');

      final localDeletedUids =
          await _db.getUnsyncedDeletedRecordUids(_userProvider.userCode);
      if (localDeletedUids.isNotEmpty) {
        debugPrint('[SyncService] 上传本地删除记录: ${localDeletedUids.length} 条');
        await _apiClient.notifyServerDeletions(localDeletedUids);
        await _db.markRecordsAsSynced(localDeletedUids);
      }

      final lastSyncTime =
          await _db.getLastSyncTime('DeletedRecords', 'Download');

      var page = 0;
      const pageSize = 100;
      int totalDeleted = 0;

      while (true) {
        final response = await _apiClient.downloadDeletedRecordIds(
          lastSyncTime: lastSyncTime?.toIso8601String(),
          page: page,
          pageSize: pageSize,
        );

        if (!response.success || response.records.isEmpty) {
          break;
        }

        await _db.syncDeletedCollectionRecords(response.records);
        await _db.syncDeletedRawCollectionRecords(response.records);
        await _db.syncDeletedInspectionRecords(response.records);

        totalDeleted += response.records.length;
        debugPrint('[SyncService] 已处理服务器删除记录: ${response.records.length} 条');

        if (!response.hasMore) {
          break;
        }

        page++;
      }

      if (totalDeleted > 0) {
        await _db.updateSyncVersion(
          tableName: 'DeletedRecords',
          syncType: 'Download',
          syncTime: DateTime.now(),
          recordCount: totalDeleted,
          userName: _userProvider.userCode,
        );
      }

      debugPrint('[SyncService] 删除记录同步完成');
    } catch (e) {
      debugPrint('[SyncService] 同步删除记录失败: $e');
    }
  }

  /// 手动触发同步（供UI调用）
  Future<void> triggerSync() async {
    debugPrint('[SyncService] 手动触发同步');
    await performSync();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }
}
