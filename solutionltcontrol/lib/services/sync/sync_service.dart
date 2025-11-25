import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/services/api/paged_response.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';

import '../../config/user_aware_provider.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../data/entity/raw_data_collection_record_entity.dart';
import '../api/api_client_http.dart';
import '../database/app_database.dart';

class SyncService extends UserAwareProvider {
  Timer? _syncTimer;
  bool _isSyncing = false;
  bool _hasPendingSync = false; // 标记是否有待处理的同步请求
  final AppDatabase _db = AppDatabase();
  late final ApiClientHttp _apiClient;
  final UserProvider _userProvider;
  SyncService(this._userProvider) {
    _apiClient = ApiClientHttp(_userProvider);
  }

  @override
  Future<void> onUserChanged() async {
    // 停止旧的定时器
    _syncTimer?.cancel();
    _syncTimer = null;

    if (_userProvider.isLoggedIn) {
      debugPrint('[SyncService] 用户已登录，启动同步服务');

      // 立即执行一次同步
      await performSync();

      // 启动定时同步（每10分钟）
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
      // 如果正在同步，标记有待处理的同步请求
      _hasPendingSync = true;
      debugPrint('[SyncService] 同步正在进行中，标记待处理同步请求');
      return;
    }

    _isSyncing = true;
    _hasPendingSync = false;

    try {
      debugPrint('[SyncService] 开始执行同步...');
      final startTime = DateTime.now();

      // 1. 上传本地数据到服务器
      await _uploadLocalData();

      // 2. 从服务器下载数据
      await _downloadServerData();

      // 3. 同步删除记录
      await _syncDeletions();

      final duration = DateTime.now().difference(startTime);
      debugPrint('[SyncService] 同步完成，耗时: ${duration.inSeconds}秒');

      // 如果在同步过程中有新的同步请求，再次执行
      if (_hasPendingSync) {
        debugPrint('[SyncService] 检测到待处理的同步请求，再次执行同步');
        _isSyncing = false;
        await performSync();
      }
    } catch (e) {
      debugPrint('[SyncService] 同步失败: $e');
    } finally {
      _isSyncing = false;
    }
  }

  /// 上传本地数据到服务器
  Future<void> _uploadLocalData() async {
    try {
      debugPrint('[SyncService] 开始上传本地数据...');

      // 1. 上传数据采集记录
      await _uploadTable<DataCollectionRecordEntity>(
        tableName: 'DataCollectionRecord',
        getUnsyncedRecords: () =>
            _db.getUnsyncedCollectionRecords(_userProvider.username),
        uploadRecords: (records) => _apiClient.uploadCollectionRecords(records),
        markAsSynced: (uid, serverTime) =>
            _db.markCollectionRecordAsSynced(uid, serverTime),
      );

      // 2. 上传原始数据采集记录
      await _uploadTable<RawDataCollectionRecordEntity>(
        tableName: 'RawDataCollectionRecord',
        getUnsyncedRecords: () =>
            _db.getUnsyncedRawCollectionRecords(_userProvider.username),
        uploadRecords: (records) =>
            _apiClient.uploadRawCollectionRecords(records),
        markAsSynced: (uid, serverTime) =>
            _db.markRawCollectionRecordAsSynced(uid, serverTime),
      );

      // 3. 上传巡检记录
      await _uploadTable<DataInspectionRecordEntity>(
        tableName: 'DataInspectionRecord',
        getUnsyncedRecords: () =>
            _db.getUnsyncedInspectionRecords(_userProvider.username),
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
      final records = await getUnsyncedRecords();

      if (records.isEmpty) {
        debugPrint('[SyncService] $tableName: 无待上传数据');
        return;
      }

      debugPrint('[SyncService] $tableName: 开始上传 ${records.length} 条记录');

      // 分批上传（每批50条）
      const batchSize = 50;
      for (var i = 0; i < records.length; i += batchSize) {
        final batch = records.skip(i).take(batchSize).toList();
        final response = await uploadRecords(batch);

        // 标记成功上传的记录为已同步
        if (response is UploadResponse && response.success) {
          for (final uid in response.successIds) {
            await markAsSynced(uid, null);
          }
          debugPrint(
              '[SyncService] $tableName: 批次上传成功 ${response.successCount} 条');
        }
      }

      debugPrint('[SyncService] $tableName: 上传完成');
    } catch (e) {
      debugPrint('[SyncService] $tableName 上传失败: $e');
    }
  }

  /// 从服务器下载数据
  Future<void> _downloadServerData() async {
    try {
      debugPrint('[SyncService] 开始从服务器下载数据...');

      // 1. 下载数据采集记录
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

      // 2. 下载原始数据采集记录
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

      // 3. 下载巡检记录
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
      // 获取上次同步时间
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

        // 保存到数据库
        await saveRecords(response.records);
        totalDownloaded += response.records.length;

        // 更新同步版本（使用最后一条记录的时间）
        if (response.records.isNotEmpty) {
          final lastRecord = response.records.last;
          DateTime? recordTime;

          // 尝试获取记录的更新时间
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
              userName: _userProvider.username,
            );
            lastSyncTime = recordTime;
          }
        }

        debugPrint(
            '[SyncService] $tableName: 已下载 ${response.records.length} 条记录');

        // 如果没有更多数据，退出循环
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

      // 1. 上传本地删除的记录ID
      final localDeletedUids =
          await _db.getUnsyncedDeletedRecordUids(_userProvider.username);
      if (localDeletedUids.isNotEmpty) {
        debugPrint('[SyncService] 上传本地删除记录: ${localDeletedUids.length} 条');
        await _apiClient.notifyServerDeletions(localDeletedUids);
        await _db.markRecordsAsSynced(localDeletedUids);
      }

      // 2. 下载服务器删除的记录ID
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

        // 在本地标记这些记录为已删除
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

      // 更新同步版本
      if (totalDeleted > 0) {
        await _db.updateSyncVersion(
          tableName: 'DeletedRecords',
          syncType: 'Download',
          syncTime: DateTime.now(),
          recordCount: totalDeleted,
          userName: _userProvider.username,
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

  /// 获取同步状态
  bool get isSyncing => _isSyncing;
  bool get hasPendingSync => _hasPendingSync;

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }
}
