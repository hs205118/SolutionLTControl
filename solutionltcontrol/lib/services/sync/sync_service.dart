import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/error_handler.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';
import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_point_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:solutionltcontrol/services/api/paged_response.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';

import '../../config/user_aware_provider.dart';
import '../../config/user_config_provider.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_deleted_record_entity.dart';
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
  final DownloadLanguageProvider _languageProvider;
  final UserConfigProvider _userConfigProvider;

  // 同步状态和进度
  String _syncStatus = '';
  double _syncProgress = 0.0;

  // 记录上传失败次数的缓存（本次同步会话内有效）
  final Map<String, int> _uploadFailureCount = {};

  SyncService(
      this._userProvider, this._languageProvider, this._userConfigProvider) {
    _apiClient = ApiClientHttp(_userProvider);
    _syncStatus = _languageProvider.translate('sync.ready');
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
        const Duration(minutes: 2),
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
    //获取配置了允许同步
    if (!await _userConfigProvider.getSyncData()) {
      _hasPendingSync = false;
      Log.i('[SyncService] 用户配置不允许同步数据，跳过同步');
      return;
    }

    if (_isSyncing) {
      _hasPendingSync = true;
      Log.i('[SyncService] 同步正在进行中，标记待处理同步请求');
      return;
    }

    _isSyncing = true;
    _hasPendingSync = false;
    _updateStatus(_languageProvider.translate('sync.starting'), 0.0);

    // 每次新的同步周期，清空失败计数
    _uploadFailureCount.clear();

    await ErrorHandler.safeExecute(
      operation: () async {
        Log.i('[SyncService] 开始执行同步...');
        final startTime = DateTime.now();

        try {
          // 1. 上传本地数据到服务器
          _updateStatus(_languageProvider.translate('sync.uploading'), 0.1);
          await _uploadLocalData();
        } catch (e, stackTrace) {
          Log.e('[SyncService] 上传数据失败', error: e, stackTrace: stackTrace);
          // 继续执行下载，不中断整个同步流程
        }

        try {
          // 2. 从服务器下载数据
          _updateStatus(_languageProvider.translate('sync.downloading'), 0.5);
          await syncDownloadFromServer();
        } catch (e, stackTrace) {
          Log.e('[SyncService] 下载数据失败', error: e, stackTrace: stackTrace);
          // 继续执行删除同步，不中断整个同步流程
        }

        try {
          // 3. 同步删除记录
          _updateStatus(
              _languageProvider.translate('sync.syncing_deletions'), 0.9);
          await _syncDeletions();
        } catch (e, stackTrace) {
          Log.e('[SyncService] 同步删除记录失败', error: e, stackTrace: stackTrace);
        }

        final duration = DateTime.now().difference(startTime);
        _updateStatus(_languageProvider.translate('sync.completed'), 1.0);
        Log.i('[SyncService] 同步完成，耗时: ${duration.inSeconds}秒');

        if (_hasPendingSync) {
          Log.i('[SyncService] 检测到待处理的同步请求，再次执行同步');
          _isSyncing = false;
          await performSync();
        }
      },
      operationName: 'SyncService.performSync',
      onError: (error, stackTrace) {
        final errorMsg = ErrorHandler.getUserFriendlyMessage(error, null);
        _updateStatus(
            '${_languageProvider.translate('sync.failed')}: $errorMsg', 0.0);
      },
    );

    _isSyncing = false;
  }

  /// 执行完整同步（供UI调用）
  Future<SyncResult> performFullSync({
    bool showProgress = false,
    Function(String)? onProgress,
  }) async {
    return await ErrorHandler.safeExecute(
          operation: () async {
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
                message:
                    '${_languageProvider.translate('sync.completed')}: ${_languageProvider.translate('sync.uploaded')} $uploadCount, ${_languageProvider.translate('sync.downloaded')} $downloadCount',
                uploadCount: uploadCount,
                downloadCount: downloadCount,
                syncTime: startTime,
              );
            } catch (e, stackTrace) {
              Log.e('[SyncService] 完整同步失败', error: e, stackTrace: stackTrace);
              final errorMsg = ErrorHandler.getUserFriendlyMessage(e, null);
              return SyncResult(
                success: false,
                message:
                    '${_languageProvider.translate('sync.failed')}: $errorMsg',
                uploadCount: uploadCount,
                downloadCount: downloadCount,
                syncTime: startTime,
              );
            }
          },
          operationName: 'SyncService.performFullSync',
          defaultValue: SyncResult(
            success: false,
            message: _languageProvider.translate('sync.critical_error'),
            uploadCount: 0,
            downloadCount: 0,
          ),
        ) ??
        SyncResult(
          success: false,
          message: _languageProvider.translate('error.unknown'),
          uploadCount: 0,
          downloadCount: 0,
        );
  }

  /// 仅上传到服务器
  Future<SyncResult> syncUploadToServer({
    bool showProgress = false,
    Function(String)? onProgress,
  }) async {
    if (_userProvider.userCode == null || _userProvider.userCode == '') {
      return SyncResult(
        success: false,
        message: _languageProvider.translate('sync.login_required'),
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
        message:
            '${_languageProvider.translate('sync.upload_completed')}: $totalUploaded ${_languageProvider.translate('records')}',
        uploadCount: totalUploaded,
        syncTime: DateTime.now(),
      );
    } catch (e) {
      return SyncResult(
        success: false,
        message: '${_languageProvider.translate('sync.upload_failed')}: $e',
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
        message: _languageProvider.translate('sync.not_logged_in'),
        downloadCount: totalDownloaded,
      );
    }
    String strUserCode = _userProvider.userCode!;
    try {
      if (showProgress) {
        onProgress?.call('正在下载数据采集记录...');
      }

      // 下载数据采集记录
      {
        await _runDownloadData(
            userCode: strUserCode,
            tableName: 'DataCollectionPacket',
            endPoint: 'collectionPackets',
            fromJson: (json) => DataCollectionPacketEntity.fromMap(json));
      }
      {
        await _runDownloadData(
            userCode: strUserCode,
            tableName: 'DataCollectionRecord',
            endPoint: 'collectionRecords',
            fromJson: (json) => DataCollectionRecordEntity.fromMap(json));
      }
      {
        await _runDownloadData(
            userCode: strUserCode,
            tableName: 'RawDataCollectionPacket',
            endPoint: 'rawCollectionPackets',
            fromJson: (json) => RawDataCollectionPacketEntity.fromMap(json));
      }
      {
        await _runDownloadData(
            userCode: strUserCode,
            tableName: 'RawDataCollectionRecord',
            endPoint: 'rawCollectionRecords',
            fromJson: (json) => RawDataCollectionRecordEntity.fromMap(json));
      }

      {
        await _runDownloadData(
            userCode: strUserCode,
            tableName: 'DataInspectionPacket',
            endPoint: 'inspectionPackets',
            fromJson: (json) => DataInspectionPacketEntity.fromMap(json));
      }

      {
        await _runDownloadData(
            userCode: strUserCode,
            tableName: 'DataInspectionPoint',
            endPoint: 'inspectionPoints',
            fromJson: (json) => DataInspectionPointEntity.fromMap(json));
      }

      {
        await _runDownloadData(
            userCode: strUserCode,
            tableName: 'DataInspectionRecord',
            endPoint: 'inspectionRecords',
            fromJson: (json) => DataInspectionRecordEntity.fromMap(json));
      }

      if (showProgress) {
        onProgress?.call(
            '${_languageProvider.translate('sync.downloading_raw_records')}...');
      }

      return SyncResult(
        success: true,
        message:
            '${_languageProvider.translate('sync.download_completed')}: $totalDownloaded ${_languageProvider.translate('records')}',
        downloadCount: totalDownloaded,
        syncTime: DateTime.now(),
      );
    } catch (e) {
      return SyncResult(
        success: false,
        message: '${_languageProvider.translate('sync.download_failed')}: $e',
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

  Future<void> _runDownloadData<T extends BaseSyncEntity>(
      {required String userCode,
      required String tableName,
      required String endPoint,
      required T Function(Map<String, dynamic>) fromJson}) async {
    await _downloadData<T>(
      userCode: userCode,
      tableName: tableName,
      downloadRecords: (lastSyncTime) => _apiClient.downloadData(
        lastSyncTime: lastSyncTime,
        strEndPoint: endPoint,
        fromJson: fromJson,
      ),
      saveRecords: (records) async {
        return await _db.syncDataFromServer(
            tableName: tableName, records: records);
      },
    );
  }

  Future<void> _downloadData<T>({
    required String userCode,
    required String tableName,
    required Future<dynamic> Function(String? lastSyncTime) downloadRecords,
    required Future<DateTime?> Function(List<T>) saveRecords,
  }) async {
    try {
      if (_userProvider.userCode == null || _userProvider.userCode == '') {
        return;
      }

      var lastSyncTime = await _db.getLastSyncTime(
          _userProvider.userCode!, tableName, 'Download');

      int totalDownloaded = 0;

      while (true) {
        //下载数据
        final response = await downloadRecords(lastSyncTime?.toIso8601String());

        if (response is! PagedResponse<T> || !response.success) {
          debugPrint('[SyncService] $tableName: 下载失败');
          break;
        }

        if (response.records.isEmpty) {
          debugPrint('[SyncService] $tableName: 无更多数据');
          break;
        }

        //执行保存操作

        DateTime? recordTime = await saveRecords(response.records);

        if (recordTime != null) {
          await _db.updateSyncVersion(
            tableName: tableName,
            syncType: 'Download',
            syncTime: recordTime,
            userCode: _userProvider.userCode!,
          );
          lastSyncTime = recordTime;
        }

        if (!response.hasMore) {
          break;
        }
      }

      debugPrint('[SyncService] $tableName: 下载完成，共 $totalDownloaded 条');
    } catch (e) {
      debugPrint('[SyncService] $tableName 下载失败: $e');
    }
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
    } else if (record is DataDeletedRecordEntity) {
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

  /// 同步删除记录
  Future<void> _syncDeletions() async {
    try {
      if (_userProvider.userCode == null || _userProvider.userCode == '') {
        return;
      }

      debugPrint('[SyncService] 开始同步删除记录...');

      // 1. 上传本地删除记录到服务器
      await _uploadDeletedRecords();

      // 2. 从服务器下载删除记录并应用
      await _downloadAndApplyDeletions();

      debugPrint('[SyncService] 删除记录同步完成');
    } catch (e, stackTrace) {
      Log.e('[SyncService] 同步删除记录失败', error: e, stackTrace: stackTrace);
    }
  }

  /// 上传本地删除记录到服务器
  Future<void> _uploadDeletedRecords() async {
    try {
      debugPrint('[SyncService] 开始上传本地删除记录...');

      int totalUploaded = await _uploadTableOptimized<DataDeletedRecordEntity>(
        tableName: 'DataDeletedRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedDeletedRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
        ),
        uploadRecords: (records) => _apiClient.uploadDeletedRecords(records),
        batchMarkAsSynced: (uids) {
          // 转换 UploadResponseId 列表为 String 列表
          final uidStrings = uids.map((id) => id.uId).toList();
          return _db.batchMarkDeletedRecordsAsSynced(uidStrings);
        },
      );

      debugPrint('[SyncService] 本地删除记录上传完成，共 $totalUploaded 条');
    } catch (e, stackTrace) {
      Log.e('[SyncService] 上传删除记录失败', error: e, stackTrace: stackTrace);
    }
  }

  /// 从服务器下载删除记录并应用
  Future<void> _downloadAndApplyDeletions() async {
    try {
      debugPrint('[SyncService] 开始下载服务器删除记录...');

      final lastSyncTime = await _db.getLastSyncTime(
          _userProvider.userCode!, 'DataDeletedRecord', 'Download');

      int totalApplied = 0;

      while (true) {
        // 下载删除记录
        final response = await _apiClient.downloadDeletedRecords(
          lastSyncTime: lastSyncTime?.toIso8601String(),
        );

        if (!response.success || response.records.isEmpty) {
          debugPrint('[SyncService] 无更多服务器删除记录');
          break;
        }

        // 应用删除记录（标记为已删除）
        await _db.applyServerDeletions(response.records);
        totalApplied += response.records.length;

        debugPrint('[SyncService] 已应用服务器删除记录: ${response.records.length} 条');

        // 找到最新的同步时间
        DateTime? maxUpdateTime;
        for (final record in response.records) {
          if (record.updateDateTime != null) {
            if (maxUpdateTime == null ||
                record.updateDateTime!.isAfter(maxUpdateTime)) {
              maxUpdateTime = record.updateDateTime;
            }
          }
        }

        // 更新同步版本
        if (maxUpdateTime != null) {
          await _db.updateSyncVersion(
            tableName: 'DataDeletedRecord',
            syncType: 'Download',
            syncTime: maxUpdateTime,
            userCode: _userProvider.userCode!,
          );
        }

        if (!response.hasMore) {
          break;
        }
      }

      debugPrint('[SyncService] 服务器删除记录下载完成，共应用 $totalApplied 条');
    } catch (e, stackTrace) {
      Log.e('[SyncService] 下载删除记录失败', error: e, stackTrace: stackTrace);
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
