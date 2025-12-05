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

/// 上传配置
class UploadConfig {
  static const int pageSize = 50; // 每批上传数量
  static const int maxRetryCount = 2; // 最大重试次数
}

class SyncService extends UserAwareProvider {
  Timer? _syncTimer;
  bool _isSyncing = false;
  bool _hasPendingSync = false;
  final AppDatabase _db = AppDatabase();
  late final ApiClientHttp _apiClient;
  final UserProvider _userProvider;

  // 同步状态和进度
  String _syncStatus = '就绪';
  double _syncProgress = 0.0;

  // 记录上传失败次数的缓存（本次同步会话内有效）
  final Map<String, int> _uploadFailureCount = {};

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

  @override
  Future<void> onUserChanged() async {
    _syncTimer?.cancel();
    _syncTimer = null;

    // 清空失败计数缓存
    _uploadFailureCount.clear();

    if (_userProvider.isLoggedIn) {
      debugPrint('[SyncService] 用户已登录，启动同步服务');
      //异步方式执行数据同步
      performSync();

      _syncTimer = Timer.periodic(
        const Duration(minutes: 10),
        (_) => performSync(),
      );
    } else {
      debugPrint('[SyncService] 用户已登出，停止同步服务');
    }
  }

  /// 更新同步状态
  void _updateStatus(String status, double progress) {
    _syncStatus = status;
    _syncProgress = progress;
    notifyListeners();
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

    // 每次新的同步周期，清空失败计数
    _uploadFailureCount.clear();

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

    // 清空失败计数
    _uploadFailureCount.clear();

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
    if (_userProvider.userCode == null || _userProvider.userCode == '') {
      return SyncResult(
        success: false,
        message: '需要先登录',
        uploadCount: 0,
      );
    }
    int totalUploaded = 0;

    try {
      if (showProgress) {
        onProgress?.call('正在上传数据采集记录...');
      }

      // 上传数据采集记录
      final collectionResult =
          await _uploadTableOptimized<DataCollectionRecordEntity>(
        tableName: 'DataCollectionRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedCollectionRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
          excludeUids: excludeUids,
        ),
        uploadRecords: (records) => _apiClient.uploadCollectionRecords(records),
        batchMarkAsSynced: (uids) =>
            _db.batchMarkCollectionRecordsAsSynced(uids),
      );
      totalUploaded += collectionResult;

      if (showProgress) {
        onProgress?.call('正在上传原始数据采集记录...');
      }

      // 上传原始数据采集记录
      final rawResult =
          await _uploadTableOptimized<RawDataCollectionRecordEntity>(
        tableName: 'RawDataCollectionRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedRawCollectionRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
          excludeUids: excludeUids,
        ),
        uploadRecords: (records) =>
            _apiClient.uploadRawCollectionRecords(records),
        batchMarkAsSynced: (uids) =>
            _db.batchMarkRawCollectionRecordsAsSynced(uids),
      );
      totalUploaded += rawResult;

      if (showProgress) {
        onProgress?.call('正在上传巡检记录...');
      }

      // 上传巡检记录
      final inspectionResult =
          await _uploadTableOptimized<DataInspectionRecordEntity>(
        tableName: 'DataInspectionRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedInspectionRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
          excludeUids: excludeUids,
        ),
        uploadRecords: (records) => _apiClient.uploadInspectionRecords(records),
        batchMarkAsSynced: (uids) =>
            _db.batchMarkInspectionRecordsAsSynced(uids),
      );
      totalUploaded += inspectionResult;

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
    if (_userProvider.userCode == null || _userProvider.userCode == '') {
      return SyncResult(
        success: false,
        message: '未登录',
        downloadCount: totalDownloaded,
      );
    }
    String strUserCode = _userProvider.userCode!;
    try {
      if (showProgress) {
        onProgress?.call('正在下载数据采集记录...');
      }

      // 下载数据采集记录
      await _downloadTable<DataCollectionRecordEntity>(
        userName: strUserCode,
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
        userName: strUserCode,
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
        userName: strUserCode,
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

  // ==================== 优化后的上传方法 ====================

  /// 上传本地数据到服务器（优化版）
  Future<void> _uploadLocalData() async {
    try {
      debugPrint('[SyncService] 开始上传本地数据...');

      await _uploadTableOptimized<DataCollectionRecordEntity>(
        tableName: 'DataCollectionRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedCollectionRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
          excludeUids: excludeUids,
        ),
        uploadRecords: (records) => _apiClient.uploadCollectionRecords(records),
        batchMarkAsSynced: (uids) =>
            _db.batchMarkCollectionRecordsAsSynced(uids),
      );

      await _uploadTableOptimized<RawDataCollectionRecordEntity>(
        tableName: 'RawDataCollectionRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedRawCollectionRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
          excludeUids: excludeUids,
        ),
        uploadRecords: (records) =>
            _apiClient.uploadRawCollectionRecords(records),
        batchMarkAsSynced: (uids) =>
            _db.batchMarkRawCollectionRecordsAsSynced(uids),
      );

      await _uploadTableOptimized<DataInspectionRecordEntity>(
        tableName: 'DataInspectionRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedInspectionRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
          excludeUids: excludeUids,
        ),
        uploadRecords: (records) => _apiClient.uploadInspectionRecords(records),
        batchMarkAsSynced: (uids) =>
            _db.batchMarkInspectionRecordsAsSynced(uids),
      );

      debugPrint('[SyncService] 本地数据上传完成');
    } catch (e) {
      debugPrint('[SyncService] 上传本地数据失败: $e');
    }
  }

  /// 优化后的通用上传表数据方法
  ///
  /// 特性：
  /// 1. 分页获取数据，减少内存占用
  /// 2. 批量标记已同步，减少数据库操作
  /// 3. 失败重试限制（最多重试2次）
  /// 4. 排除已失败多次的记录
  Future<int> _uploadTableOptimized<T>({
    required String tableName,
    required Future<List<T>> Function(
            int page, int pageSize, List<String> excludeUids)
        getUnsyncedRecords,
    required Future<UploadResponse> Function(List<T>) uploadRecords,
    required Future<int> Function(List<UploadResponseId> successRecordUIds)
        batchMarkAsSynced,
  }) async {
    int totalUploaded = 0;
    int page = 0;

    // 获取需要排除的 UIDs（失败次数超过限制的）
    List<String> excludeUids = _getExcludedUids(tableName);

    try {
      while (true) {
        // 分页获取未同步记录，排除已失败多次的记录
        final records = await getUnsyncedRecords(
          page,
          UploadConfig.pageSize,
          excludeUids,
        );

        if (records.isEmpty) {
          debugPrint('[SyncService] $tableName: 无更多待上传数据');
          break;
        }

        debugPrint(
            '[SyncService] $tableName: 开始上传第 ${page + 1} 批，共 ${records.length} 条记录');

        try {
          final response = await uploadRecords(records);

          // 处理成功的记录
          if (response.successRecordUIds.isNotEmpty) {
            // 批量标记为已同步
            await batchMarkAsSynced(response.successRecordUIds);
            totalUploaded += response.successRecordUIds.length;

            debugPrint(
                '[SyncService] $tableName: 批次上传成功 ${response.successRecordUIds.length} 条');

            // 清除成功记录的失败计数
            for (final curRecord in response.successRecordUIds) {
              var curUid = curRecord.uId;
              _uploadFailureCount.remove('$tableName:$curUid');
            }
          }

          // 处理失败的记录
          if (response.failedRecordUIds.isNotEmpty) {
            for (final failed in response.failedRecordUIds) {
              _incrementFailureCount(tableName, failed.uId);
              debugPrint('[SyncService] $tableName: 记录 ${failed.uId} 上传失败');
            }

            // 更新排除列表
            excludeUids = _getExcludedUids(tableName);
          }

          // 如果本批次全部失败，跳出循环避免无限重试
          if (response.successRecordUIds.isEmpty &&
              response.failedRecordUIds.isNotEmpty) {
            debugPrint('[SyncService] $tableName: 本批次全部失败，跳过');
            page++;
            continue;
          }

          // 继续下一页（如果有更多数据）
          // 注意：由于成功的已被标记，下一次查询会自动跳过
          // 但如果全部成功，page 不需要增加，因为数据库会返回新的未同步数据
          // 如果有失败的，需要增加 page 来跳过失败的
          if (response.failedRecordUIds.isNotEmpty) {
            page++;
          }
        } catch (e) {
          debugPrint('[SyncService] $tableName 批次上传异常: $e');

          // 为本批次所有记录增加失败计数
          for (final record in records) {
            final uid = _getRecordUid(record);
            if (uid != null) {
              _incrementFailureCount(tableName, uid);
            }
          }

          // 更新排除列表
          excludeUids = _getExcludedUids(tableName);
          page++;
          continue;
        }
      }

      debugPrint('[SyncService] $tableName: 上传完成，共 $totalUploaded 条');
      return totalUploaded;
    } catch (e) {
      debugPrint('[SyncService] $tableName 上传失败: $e');
      return totalUploaded;
    }
  }

  /// 获取记录的 UID
  String? _getRecordUid<T>(T record) {
    if (record is DataCollectionRecordEntity) {
      return record.uid;
    } else if (record is RawDataCollectionRecordEntity) {
      return record.uid;
    } else if (record is DataInspectionRecordEntity) {
      return record.uid;
    }
    return null;
  }

  /// 增加失败计数
  void _incrementFailureCount(String tableName, String uid) {
    final key = '$tableName:$uid';
    _uploadFailureCount[key] = (_uploadFailureCount[key] ?? 0) + 1;
    debugPrint('[SyncService] $key 失败次数: ${_uploadFailureCount[key]}');
  }

  /// 获取需要排除的 UIDs（失败次数超过限制的）
  List<String> _getExcludedUids(String tableName) {
    final excludeUids = <String>[];

    _uploadFailureCount.forEach((key, count) {
      if (key.startsWith('$tableName:') &&
          count >= UploadConfig.maxRetryCount) {
        final uid = key.substring('$tableName:'.length);
        excludeUids.add(uid);
      }
    });

    if (excludeUids.isNotEmpty) {
      debugPrint(
          '[SyncService] $tableName: 排除 ${excludeUids.length} 条已失败多次的记录');
    }

    return excludeUids;
  }

  // ==================== 下载方法 ====================

  /// 从服务器下载数据
  Future<void> _downloadServerData() async {
    try {
      if (_userProvider.userCode == null || _userProvider.userCode == '') {
        return;
      }
      String strUserCode = _userProvider.userCode!;
      debugPrint('[SyncService] 开始从服务器下载数据...');

      await _downloadTable<DataCollectionRecordEntity>(
        userName: strUserCode,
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
        userName: strUserCode,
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
        userName: strUserCode,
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
    required String userName,
    required String tableName,
    required Future<dynamic> Function(
            String? lastSyncTime, int page, int pageSize)
        downloadRecords,
    required Future<void> Function(List<T>) saveRecords,
  }) async {
    try {
      if (_userProvider.userCode == null || _userProvider.userCode == '') {
        return;
      }

      var lastSyncTime = await _db.getLastSyncTime(
          _userProvider.userCode!, tableName, 'Download');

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
      if (_userProvider.userCode == null || _userProvider.userCode == '') {
        return;
      }
      debugPrint('[SyncService] 开始同步删除记录...');

      final localDeletedUids =
          await _db.getUnsyncedDeletedRecordUids(_userProvider.userCode);
      if (localDeletedUids.isNotEmpty) {
        debugPrint('[SyncService] 上传本地删除记录: ${localDeletedUids.length} 条');
        await _apiClient.notifyServerDeletions(localDeletedUids);
        await _db.markRecordsAsSynced(localDeletedUids);
      }

      final lastSyncTime = await _db.getLastSyncTime(
          _userProvider.userCode!, 'DeletedRecords', 'Download');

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

  /// 清除失败记录的重试限制（允许重新上传）
  void clearUploadFailures([String? tableName]) {
    if (tableName != null) {
      _uploadFailureCount
          .removeWhere((key, _) => key.startsWith('$tableName:'));
      debugPrint('[SyncService] 已清除 $tableName 的失败计数');
    } else {
      _uploadFailureCount.clear();
      debugPrint('[SyncService] 已清除所有失败计数');
    }
  }

  /// 获取当前失败的记录数
  int getFailedRecordCount([String? tableName]) {
    if (tableName != null) {
      return _uploadFailureCount.keys
          .where((key) =>
              key.startsWith('$tableName:') &&
              _uploadFailureCount[key]! >= UploadConfig.maxRetryCount)
          .length;
    }
    return _uploadFailureCount.values
        .where((count) => count >= UploadConfig.maxRetryCount)
        .length;
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _uploadFailureCount.clear();
    super.dispose();
  }
}
