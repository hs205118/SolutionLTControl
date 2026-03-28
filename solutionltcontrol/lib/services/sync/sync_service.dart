import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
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
  // 使用 GetIt 获取单例
  AppDatabase get _db => GetIt.I<AppDatabase>();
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
      Log.i('[SyncService] 用户已登录，启动同步服务');
      //异步方式执行数据同步
      performSync();

      _syncTimer = Timer.periodic(
        const Duration(minutes: 2),
        (_) => performSync(),
      );
    } else {
      Log.i('[SyncService] 用户已登出，停止同步服务');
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
          // 1. 同步删除记录（优先执行，确保删除操作先同步）
          _updateStatus(
              _languageProvider.translate('sync.syncing_deletions'), 0.1);
          await _syncDeletions();
        } catch (e, stackTrace) {
          Log.e('[SyncService] 同步删除记录失败', error: e, stackTrace: stackTrace);
          // 继续执行下一步，不中断整个同步流程
        }

        try {
          // 2. 上传本地数据到服务器
          _updateStatus(_languageProvider.translate('sync.uploading'), 0.4);
          await _uploadLocalData();
        } catch (e, stackTrace) {
          Log.e('[SyncService] 上传数据失败', error: e, stackTrace: stackTrace);
          // 继续执行下一步，不中断整个同步流程
        }

        try {
          // 3. 从服务器下载数据
          _updateStatus(_languageProvider.translate('sync.downloading'), 0.7);
          await syncDownloadFromServer();
        } catch (e, stackTrace) {
          Log.e('[SyncService] 下载数据失败', error: e, stackTrace: stackTrace);
          // 继续执行，不中断整个同步流程
        }

        // 每次同步完成后，更新最后同步时间记录
        try {
          await _db.updateSyncVersion(
            tableName: 'LastUpdateTime',
            syncType: 'RecordTime',
            syncTime: DateTime.now(),
            userCode: _userProvider.userCode!,
          );
          Log.i('[SyncService] 已更新最后同步时间记录');
        } catch (e) {
          Log.i('[SyncService] 更新最后同步时间失败: $e');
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
    final startTime = DateTime.now();

    // 直接调用 performSync 执行同步
    // 修改时间：2026-03-27  修改原因：performSync已await完成时_isSyncing已被重置，移除无效的busy-wait轮询
    await performSync();

    // 返回同步结果
    return SyncResult(
      success: true,
      message: _languageProvider.translate('sync.completed'),
      uploadCount: 0,
      downloadCount: 0,
      syncTime: startTime,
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

  /// 获取最新的同步时间
  Future<DateTime?> getLatestSyncTime() async {
    if (_userProvider.userCode == null || _userProvider.userCode == '') {
      return null;
    }

    // 优先查询特殊的LastUpdateTime记录（每次同步完成后更新）
    final lastUpdateTime = await _db.getLastSyncTime(
      _userProvider.userCode!,
      'LastUpdateTime',
      'RecordTime',
    );

    if (lastUpdateTime != null) {
      return lastUpdateTime;
    }

    // 如果没有特殊记录，则查询所有表中最新的同步时间（兜底方案）
    return await _db.getLatestSyncTime(_userProvider.userCode!);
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
        Log.i(
            "[$tableName]  Last Download Time:${(lastSyncTime == null) ? "" : lastSyncTime.toIso8601String()}");
        //下载数据
        final response = await downloadRecords(lastSyncTime?.toIso8601String());

        if (response is! PagedResponse<T> || !response.success) {
          Log.i('[SyncService] $tableName: 下载失败');
          break;
        }

        if (response.records.isEmpty) {
          Log.i('[SyncService] $tableName: 无更多数据');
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

        // 修改时间：2026-03-27  修改原因：修复recordTime为null时若hasMore=true会无限循环请求同一批数据的问题
        if (recordTime == null) {
          Log.i('[SyncService] $tableName: 保存记录返回null，终止下载循环避免无限请求');
          break;
        }

        totalDownloaded += response.records.length;

        if (!response.hasMore) {
          break;
        }
      }

      Log.i('[SyncService] $tableName: 下载完成，共 $totalDownloaded 条');
    } catch (e) {
      Log.i('[SyncService] $tableName 下载失败: $e');
    }
  }

  // ==================== 优化后的上传方法 ====================

  /// 上传本地数据到服务器（优化版）
  Future<void> _uploadLocalData() async {
    try {
      Log.i('[SyncService] 开始上传本地数据...');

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

      Log.i('[SyncService] 本地数据上传完成');
    } catch (e) {
      Log.i('[SyncService] 上传本地数据失败: $e');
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
    int maxIterations = 100; // 最大循环次数，防止死循环
    int iteration = 0;
    int consecutiveEmptyBatches = 0; // 连续空批次计数

    // 获取需要排除的 UIDs（失败次数超过限制的）
    List<String> excludeUids = _getExcludedUids(tableName);

    Log.i('[SyncService] $tableName: 开始上传，排除 ${excludeUids.length} 条失败记录');

    try {
      while (iteration < maxIterations) {
        iteration++;

        // 分页获取未同步记录，排除已失败多次的记录
        final records = await getUnsyncedRecords(
          page,
          UploadConfig.pageSize,
          excludeUids,
        );

        if (records.isEmpty) {
          consecutiveEmptyBatches++;
          Log.i('[SyncService] $tableName: 第 $iteration 次迭代，无更多待上传数据');

          // 如果连续多次查询为空，退出
          if (consecutiveEmptyBatches >= 2) {
            Log.i('[SyncService] $tableName: 连续查询为空，退出');
            break;
          }

          page++;
          continue;
        }

        consecutiveEmptyBatches = 0; // 重置计数器

        Log.i(
            '[SyncService] $tableName: 第 $iteration 次迭代，开始上传第 ${page + 1} 页，共 ${records.length} 条记录');

        try {
          final response = await uploadRecords(records);

          // 处理成功的记录
          if (response.successRecordUIds.isNotEmpty) {
            // 批量标记为已同步
            await batchMarkAsSynced(response.successRecordUIds);
            totalUploaded += response.successRecordUIds.length;

            Log.i(
                '[SyncService] $tableName: 批次上传成功 ${response.successRecordUIds.length} 条');

            // 清除成功记录的失败计数
            for (final curRecord in response.successRecordUIds) {
              var curUid = curRecord.uId;
              _uploadFailureCount.remove('$tableName:$curUid');
            }
          }

          // 处理失败的记录
          if (response.failedRecordUIds.isNotEmpty) {
            Log.i(
                '[SyncService] $tableName: 批次上传失败 ${response.failedRecordUIds.length} 条');

            for (final failed in response.failedRecordUIds) {
              _incrementFailureCount(tableName, failed.uId);
            }

            // 更新排除列表
            excludeUids = _getExcludedUids(tableName);
          }

          // 修改时间：2026-03-28  修改原因：修复API静默失败（返回空成功和失败列表）时循环不推进导致死循环的问题
          // 如果成功和失败列表都为空，说明API调用可能静默失败，跳到下一页避免死循环
          if (response.successRecordUIds.isEmpty &&
              response.failedRecordUIds.isEmpty &&
              records.isNotEmpty) {
            Log.i('[SyncService] $tableName: API返回空结果（可能是请求失败），跳到下一页');

            // 为本批次所有记录增加失败计数
            for (final record in records) {
              final uid = _getRecordUid(record);
              if (uid != null) {
                _incrementFailureCount(tableName, uid);
              }
            }
            excludeUids = _getExcludedUids(tableName);
            page++;
            continue;
          }

          // 如果本批次全部失败，跳过到下一页
          if (response.successRecordUIds.isEmpty &&
              response.failedRecordUIds.isNotEmpty) {
            Log.i('[SyncService] $tableName: 本批次全部失败，跳到下一页');
            page++;
            continue;
          }

          // 如果有失败的记录，增加 page 来跳过它们
          // 如果全部成功，page 不增加，因为数据库会返回新的未同步数据
          if (response.failedRecordUIds.isNotEmpty) {
            page++;
          }
        } catch (e) {
          Log.i('[SyncService] $tableName 批次上传异常: $e');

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

      if (iteration >= maxIterations) {
        Log.i('[SyncService] $tableName: 达到最大迭代次数 $maxIterations，退出以防止死循环');
      }

      Log.i('[SyncService] $tableName: 上传完成，共 $totalUploaded 条');
      return totalUploaded;
    } catch (e) {
      Log.i('[SyncService] $tableName 上传失败: $e');
      return totalUploaded;
    }
  }

  // 修改时间：2026-03-28  修改原因：DataDeletedRecordEntity返回recordUid以匹配服务器返回的ID格式，保持失败追踪一致性
  /// 获取记录的 UID
  String? _getRecordUid<T>(T record) {
    if (record is DataCollectionRecordEntity) {
      return record.uid;
    } else if (record is RawDataCollectionRecordEntity) {
      return record.uid;
    } else if (record is DataInspectionRecordEntity) {
      return record.uid;
    } else if (record is DataDeletedRecordEntity) {
      return record.recordUid;
    }
    return null;
  }

  /// 增加失败计数
  void _incrementFailureCount(String tableName, String uid) {
    final key = '$tableName:$uid';
    _uploadFailureCount[key] = (_uploadFailureCount[key] ?? 0) + 1;
    Log.i('[SyncService] $key 失败次数: ${_uploadFailureCount[key]}');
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
      Log.i('[SyncService] $tableName: 排除 ${excludeUids.length} 条已失败多次的记录');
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

      Log.i('[SyncService] 开始同步删除记录...');

      // 1. 上传本地删除记录到服务器
      await _uploadDeletedRecords();

      // 2. 从服务器下载删除记录并应用
      //await _downloadAndApplyDeletions();

      Log.i('[SyncService] 删除记录同步完成');
    } catch (e, stackTrace) {
      Log.e('[SyncService] 同步删除记录失败', error: e, stackTrace: stackTrace);
    }
  }

  /// 上传本地删除记录到服务器
  Future<void> _uploadDeletedRecords() async {
    try {
      Log.i('[SyncService] 开始上传本地删除记录...');

      // 先快速检查是否有未同步的删除记录
      final firstBatch = await _db.getUnsyncedDeletedRecordsPaged(
        _userProvider.userCode,
        page: 0,
        pageSize: 1,
        excludeUids: [],
      );

      if (firstBatch.isEmpty) {
        Log.i('[SyncService] 没有待上传的删除记录，跳过');
        return;
      }

      Log.i('[SyncService] 检测到 ${firstBatch.length} 条待上传的删除记录，开始处理...');

      // 添加超时保护，最多30秒
      int totalUploaded = await _uploadTableOptimized<DataDeletedRecordEntity>(
        tableName: 'DataDeletedRecord',
        getUnsyncedRecords: (page, pageSize, excludeUids) =>
            _db.getUnsyncedDeletedRecordsPaged(
          _userProvider.userCode,
          page: page,
          pageSize: pageSize,
          excludeUids: excludeUids,
        ),
        uploadRecords: (records) => _apiClient.uploadDeletedRecords(records),
        batchMarkAsSynced: (uids) {
          // 转换 UploadResponseId 列表为 String 列表
          final uidStrings = uids.map((id) => id.uId).toList();
          return _db.batchMarkDeletedRecordsAsSynced(uidStrings);
        },
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          Log.i('[SyncService] 删除记录上传超时（30秒），终止操作');
          return 0;
        },
      );

      Log.i('[SyncService] 本地删除记录上传完成，共 $totalUploaded 条');
    } catch (e, stackTrace) {
      Log.e('[SyncService] 上传删除记录失败', error: e, stackTrace: stackTrace);
    }
  }

  /// 从服务器下载删除记录并应用
  Future<void> downloadAndApplyDeletions() async {
    try {
      Log.i('[SyncService] 开始下载服务器删除记录...');

      final lastSyncTime = await _db.getLastSyncTime(
          _userProvider.userCode!, 'DataDeletedRecord', 'Download');

      int totalApplied = 0;

      while (true) {
        // 下载删除记录
        final response = await _apiClient.downloadDeletedRecords(
          lastSyncTime: lastSyncTime?.toIso8601String(),
        );

        if (!response.success || response.records.isEmpty) {
          Log.i('[SyncService] 无更多服务器删除记录');
          break;
        }

        // 应用删除记录（标记为已删除）
        await _db.applyServerDeletions(response.records);
        totalApplied += response.records.length;

        Log.i('[SyncService] 已应用服务器删除记录: ${response.records.length} 条');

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

      Log.i('[SyncService] 服务器删除记录下载完成，共应用 $totalApplied 条');
    } catch (e, stackTrace) {
      Log.e('[SyncService] 下载删除记录失败', error: e, stackTrace: stackTrace);
    }
  }

  /// 手动触发同步（供UI调用）
  Future<void> triggerSync() async {
    Log.i('[SyncService] 手动触发同步');
    await performSync();
  }

  /// 清除失败记录的重试限制（允许重新上传）
  void clearUploadFailures([String? tableName]) {
    if (tableName != null) {
      _uploadFailureCount
          .removeWhere((key, _) => key.startsWith('$tableName:'));
      Log.i('[SyncService] 已清除 $tableName 的失败计数');
    } else {
      _uploadFailureCount.clear();
      Log.i('[SyncService] 已清除所有失败计数');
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
