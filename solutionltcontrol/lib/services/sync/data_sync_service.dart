import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:uuid/uuid.dart';
import 'package:device_info_plus/device_info_plus.dart';
import '../../config/app_config.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../data/entity/raw_data_collection_record_entity.dart';
import '../database/app_database.dart';
import '../../providers/language_provider.dart';

/// 优化的数据同步服务
class DataSyncService extends ChangeNotifier {
  UserProvider? _userProvider;
  LanguageProvider? _languageProvider;

  static final DataSyncService _instance = DataSyncService._internal();
  factory DataSyncService() => _instance;
  DataSyncService._internal();

  final AppDatabase db = AppDatabase();

  Timer? _uploadTimer;
  Timer? _downloadTimer;
  bool _isSyncing = false;
  String? _deviceId;
  double _syncProgress = 0.0;
  String _syncStatus = '';

  bool get isSyncing => _isSyncing;
  double get syncProgress => _syncProgress;
  String get syncStatus => _syncStatus;

  /// 获取设备ID
  Future<String> get deviceId async {
    if (_deviceId != null) return _deviceId!;

    try {
      final deviceInfo = DeviceInfoPlugin();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidInfo = await deviceInfo.androidInfo;
        _deviceId = androidInfo.id;
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosInfo = await deviceInfo.iosInfo;
        _deviceId = iosInfo.identifierForVendor;
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        final windowsInfo = await deviceInfo.windowsInfo;
        _deviceId = windowsInfo.deviceId;
      } else {
        _deviceId = const Uuid().v4();
      }
    } catch (e) {
      _deviceId = const Uuid().v4();
    }

    return _deviceId!;
  }

  /// 初始化同步服务
  Future<void> initialize({
    required UserProvider userProvider,
    required LanguageProvider languageProvider,
  }) async {
    _userProvider = userProvider;
    _languageProvider = languageProvider;
    
    debugPrint('初始化数据同步服务...');

    // 启动时立即执行一次双向同步
    await performFullSync(showProgress: false);

    // 启动定时上传任务（每10分钟）
    _startUploadTimer();

    // 启动定时下载任务（每30分钟）
    _startDownloadTimer();

    // 清理超过30天的同步日志
    await db.clearOldSyncLogs(days: 30);
  }

  /// 停止同步服务
  void dispose() {
    _uploadTimer?.cancel();
    _downloadTimer?.cancel();
    _uploadTimer = null;
    _downloadTimer = null;
    super.dispose();
  }

  /// 启动定时上传任务
  void _startUploadTimer() {
    _uploadTimer?.cancel();
    _uploadTimer = Timer.periodic(
      const Duration(minutes: 10),
      (timer) async {
        if (!_isSyncing && _userProvider?.isLoggedIn == true) {
          await syncUploadToServer(showProgress: false);
        }
      },
    );
  }

  /// 启动定时下载任务
  void _startDownloadTimer() {
    _downloadTimer?.cancel();
    _downloadTimer = Timer.periodic(
      const Duration(minutes: 30),
      (timer) async {
        if (!_isSyncing && _userProvider?.isLoggedIn == true) {
          await syncDownloadFromServer(showProgress: false);
        }
      },
    );
  }

  /// 更新同步状态
  void _updateStatus(String status, {double? progress}) {
    _syncStatus = status;
    if (progress != null) {
      _syncProgress = progress;
    }
    notifyListeners();
  }

  /// 执行完整的双向同步
  Future<SyncResult> performFullSync({bool showProgress = true}) async {
    if (_isSyncing) {
      return SyncResult(
        success: false,
        message: _languageProvider?.translate('sync_in_progress') ?? 
                 '同步正在进行中',
      );
    }

    _isSyncing = true;
    _syncProgress = 0.0;
    final startTime = DateTime.now();

    try {
      // 第一步：上传本地变更 (0% - 50%)
      _updateStatus(
        _languageProvider?.translate('uploading_local_changes') ?? 
        '正在上传本地变更...',
        progress: 0.0,
      );
      
      final uploadResult = await syncUploadToServer(showProgress: false);
      _syncProgress = 0.5;
      notifyListeners();

      // 第二步：下载服务器更新 (50% - 100%)
      _updateStatus(
        _languageProvider?.translate('downloading_server_updates') ?? 
        '正在下载服务器更新...',
        progress: 0.5,
      );
      
      final downloadResult = await syncDownloadFromServer(showProgress: false);
      _syncProgress = 1.0;
      notifyListeners();

      final duration = DateTime.now().difference(startTime);
      final totalUploaded = uploadResult.uploadedCount ?? 0;
      final totalDownloaded = downloadResult.downloadedCount ?? 0;

      final message = _languageProvider?.translate('sync_completed') ?? 
                      '同步完成';
      final detailMessage = 
          '${_languageProvider?.translate('uploaded') ?? "上传"}: $totalUploaded, '
          '${_languageProvider?.translate('downloaded') ?? "下载"}: $totalDownloaded';

      _updateStatus('$message - $detailMessage', progress: 1.0);

      return SyncResult(
        success: uploadResult.success && downloadResult.success,
        message: '$message\n$detailMessage',
        uploadedCount: totalUploaded,
        downloadedCount: totalDownloaded,
        errors: [...uploadResult.errors, ...downloadResult.errors],
      );
    } catch (e) {
      debugPrint('完整同步失败: $e');
      final errorMsg = _languageProvider?.translate('sync_failed') ?? '同步失败';
      _updateStatus('$errorMsg: $e', progress: 0.0);
      
      return SyncResult(
        success: false,
        message: '$errorMsg: $e',
      );
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// 手动触发：上传数据到服务器
  Future<SyncResult> syncUploadToServer({bool showProgress = true}) async {
    if (_isSyncing && showProgress) {
      return SyncResult(
        success: false,
        message: _languageProvider?.translate('sync_in_progress') ?? 
                 '同步正在进行中',
      );
    }

    final wasAlreadySyncing = _isSyncing;
    if (!wasAlreadySyncing) {
      _isSyncing = true;
      _syncProgress = 0.0;
    }

    final startTime = DateTime.now();
    final results = <String, int>{};
    final errors = <String>[];
    final userName = _userProvider?.userName;

    try {
      // 1. 上传数据采集记录 (0% - 33%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('uploading_collection_records') ?? 
          '正在上传数据采集记录...',
          progress: 0.0,
        );
      }

      final collectionResult = await _uploadCollectionRecords(userName);
      results['DataCollectionRecord'] = collectionResult.uploadedCount;
      if (collectionResult.errors.isNotEmpty) {
        errors.addAll(collectionResult.errors);
      }

      // 2. 上传原始数据采集记录 (33% - 66%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('uploading_raw_collection_records') ?? 
          '正在上传原始数据采集记录...',
          progress: 0.33,
        );
      }

      final rawCollectionResult = await _uploadRawCollectionRecords(userName);
      results['RawDataCollectionRecord'] = rawCollectionResult.uploadedCount;
      if (rawCollectionResult.errors.isNotEmpty) {
        errors.addAll(rawCollectionResult.errors);
      }

      // 3. 上传巡检记录 (66% - 90%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('uploading_inspection_records') ?? 
          '正在上传巡检记录...',
          progress: 0.66,
        );
      }

      final inspectionResult = await _uploadInspectionRecords(userName);
      results['DataInspectionRecord'] = inspectionResult.uploadedCount;
      if (inspectionResult.errors.isNotEmpty) {
        errors.addAll(inspectionResult.errors);
      }

      // 4. 同步删除记录 (90% - 100%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('syncing_deleted_records') ?? 
          '正在同步删除记录...',
          progress: 0.90,
        );
      }

      final deletedUids = await db.getUnsyncedDeletedRecordUids(userName);
      if (deletedUids.isNotEmpty) {
        await _notifyServerDeletedRecords(deletedUids);
        await db.markRecordsAsSynced(deletedUids);
        results['DeletedRecords'] = deletedUids.length;
      }

      final duration = DateTime.now().difference(startTime);
      final totalCount = results.values.fold(0, (sum, count) => sum + count);

      // 记录同步日志
      await _logSync(
        syncType: 'Upload',
        tableName: 'All',
        recordCount: totalCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: duration.inMilliseconds,
        details: jsonEncode(results),
      );

      if (showProgress) {
        final successMsg = _languageProvider?.translate('upload_completed') ?? 
                          '上传完成';
        _updateStatus(
          errors.isEmpty
              ? '$successMsg: $totalCount ${_languageProvider?.translate("records") ?? "条记录"}'
              : '${_languageProvider?.translate("partial_upload_failed") ?? "部分上传失败"}: ${errors.length} ${_languageProvider?.translate("errors") ?? "个错误"}',
          progress: 1.0,
        );
      }

      return SyncResult(
        success: errors.isEmpty,
        message: errors.isEmpty
            ? '${_languageProvider?.translate("upload_success") ?? "成功上传"} $totalCount ${_languageProvider?.translate("records") ?? "条记录"}'
            : '${_languageProvider?.translate("partial_upload_failed") ?? "部分上传失败"}: ${errors.length} ${_languageProvider?.translate("errors") ?? "个错误"}',
        uploadedCount: totalCount,
        errors: errors,
      );
    } catch (e) {
      debugPrint('上传同步失败: $e');

      await _logSync(
        syncType: 'Upload',
        tableName: 'All',
        recordCount: 0,
        status: 'Failed',
        errorMessage: e.toString(),
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return SyncResult(
        success: false,
        message: '${_languageProvider?.translate("upload_failed") ?? "上传失败"}: $e',
      );
    } finally {
      if (!wasAlreadySyncing) {
        _isSyncing = false;
        notifyListeners();
      }
    }
  }

  /// 手动触发：从服务器下载数据
  Future<SyncResult> syncDownloadFromServer({bool showProgress = true}) async {
    if (_isSyncing && showProgress) {
      return SyncResult(
        success: false,
        message: _languageProvider?.translate('sync_in_progress') ?? 
                 '同步正在进行中',
      );
    }

    final wasAlreadySyncing = _isSyncing;
    if (!wasAlreadySyncing) {
      _isSyncing = true;
      _syncProgress = 0.0;
    }

    final startTime = DateTime.now();
    final results = <String, int>{};
    final errors = <String>[];
    final userName = _userProvider?.userName;

    try {
      // 1. 下载数据采集记录 (0% - 25%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('downloading_collection_records') ?? 
          '正在下载数据采集记录...',
          progress: 0.0,
        );
      }

      final collectionResult = await _downloadCollectionRecords(userName);
      results['DataCollectionRecord'] = collectionResult.downloadedCount;
      if (collectionResult.errors.isNotEmpty) {
        errors.addAll(collectionResult.errors);
      }

      // 2. 下载原始数据采集记录 (25% - 50%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('downloading_raw_collection_records') ?? 
          '正在下载原始数据采集记录...',
          progress: 0.25,
        );
      }

      final rawCollectionResult = await _downloadRawCollectionRecords(userName);
      results['RawDataCollectionRecord'] = rawCollectionResult.downloadedCount;
      if (rawCollectionResult.errors.isNotEmpty) {
        errors.addAll(rawCollectionResult.errors);
      }

      // 3. 下载巡检记录 (50% - 75%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('downloading_inspection_records') ?? 
          '正在下载巡检记录...',
          progress: 0.50,
        );
      }

      final inspectionResult = await _downloadInspectionRecords(userName);
      results['DataInspectionRecord'] = inspectionResult.downloadedCount;
      if (inspectionResult.errors.isNotEmpty) {
        errors.addAll(inspectionResult.errors);
      }

      // 4. 同步删除记录 (75% - 100%)
      if (showProgress) {
        _updateStatus(
          _languageProvider?.translate('syncing_deleted_records') ?? 
          '正在同步删除记录...',
          progress: 0.75,
        );
      }

      await _syncDeletedRecordsFromServer(userName);

      final duration = DateTime.now().difference(startTime);
      final totalCount = results.values.fold(0, (sum, count) => sum + count);

      // 记录同步日志
      await _logSync(
        syncType: 'Download',
        tableName: 'All',
        recordCount: totalCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: duration.inMilliseconds,
        details: jsonEncode(results),
      );

      if (showProgress) {
        final successMsg = _languageProvider?.translate('download_completed') ?? 
                          '下载完成';
        _updateStatus(
          errors.isEmpty
              ? '$successMsg: $totalCount ${_languageProvider?.translate("records") ?? "条记录"}'
              : '${_languageProvider?.translate("partial_download_failed") ?? "部分下载失败"}: ${errors.length} ${_languageProvider?.translate("errors") ?? "个错误"}',
          progress: 1.0,
        );
      }

      return SyncResult(
        success: errors.isEmpty,
        message: errors.isEmpty
            ? '${_languageProvider?.translate("download_success") ?? "成功下载"} $totalCount ${_languageProvider?.translate("records") ?? "条记录"}'
            : '${_languageProvider?.translate("partial_download_failed") ?? "部分下载失败"}: ${errors.length} ${_languageProvider?.translate("errors") ?? "个错误"}',
        downloadedCount: totalCount,
        errors: errors,
      );
    } catch (e) {
      debugPrint('下载同步失败: $e');

      await _logSync(
        syncType: 'Download',
        tableName: 'All',
        recordCount: 0,
        status: 'Failed',
        errorMessage: e.toString(),
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return SyncResult(
        success: false,
        message: '${_languageProvider?.translate("download_failed") ?? "下载失败"}: $e',
      );
    } finally {
      if (!wasAlreadySyncing) {
        _isSyncing = false;
        notifyListeners();
      }
    }
  }

  /// 上传数据采集记录
  Future<TableSyncResult> _uploadCollectionRecords(String? userName) async {
    final startTime = DateTime.now();
    int uploadedCount = 0;
    List<String> errors = [];

    try {
      final records = await db.getUnsyncedCollectionRecords(userName);

      if (records.isEmpty) {
        return TableSyncResult(uploadedCount: 0, errors: []);
      }

      // 分批上传（每批50条）
      const batchSize = 50;
      for (var i = 0; i < records.length; i += batchSize) {
        final batch = records.skip(i).take(batchSize).toList();

        // 为每条记录加载关联的 packets
        for (var record in batch) {
          record.packets = await db.getDataCollectionPacketsById(record.uid);
        }

        try {
          final response = await _apiUploadCollectionBatch(batch, userName);

          if (response['success'] == true) {
            // 标记为已同步
            for (var record in batch) {
              await db.markCollectionRecordAsSynced(
                record.uid,
                response['serverTime'],
              );
            }
            uploadedCount += batch.length;
          } else {
            errors.add('${_languageProvider?.translate("batch_upload_failed") ?? "批次上传失败"}: ${response['message']}');
          }
        } catch (e) {
          errors.add('${_languageProvider?.translate("batch_upload_error") ?? "批次上传异常"}: $e');
        }
      }

      // 记录同步日志
      await _logSync(
        syncType: 'Upload',
        tableName: 'DataCollectionRecord',
        recordCount: uploadedCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return TableSyncResult(
        uploadedCount: uploadedCount,
        errors: errors,
      );
    } catch (e) {
      debugPrint('上传数据采集记录失败: $e');
      return TableSyncResult(
        uploadedCount: uploadedCount,
        errors: [e.toString()],
      );
    }
  }

  /// API: 批量上传数据采集记录
  Future<Map<String, dynamic>> _apiUploadCollectionBatch(
    List<DataCollectionRecordEntity> records,
    String? userName,
  ) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/collection/upload');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'Records': records.map((r) => _convertToServerFormat(r.toMap())).toList(),
            'SyncRequest': {
              'UserName': userName,
              'DeviceId': devId,
            },
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("upload_failed") ?? "上传失败"}: ${response.statusCode}');
    }
  }

  /// 上传原始数据采集记录
  Future<TableSyncResult> _uploadRawCollectionRecords(String? userName) async {
    final startTime = DateTime.now();
    int uploadedCount = 0;
    List<String> errors = [];

    try {
      final records = await db.getUnsyncedRawCollectionRecords(userName);

      if (records.isEmpty) {
        return TableSyncResult(uploadedCount: 0, errors: []);
      }

      const batchSize = 50;
      for (var i = 0; i < records.length; i += batchSize) {
        final batch = records.skip(i).take(batchSize).toList();

        for (var record in batch) {
          record.packets = await db.getRawDataCollectionPacketsById(record.uid);
        }

        try {
          final response = await _apiUploadRawCollectionBatch(batch, userName);

          if (response['success'] == true) {
            for (var record in batch) {
              await db.markRawCollectionRecordAsSynced(
                record.uid,
                response['serverTime'],
              );
            }
            uploadedCount += batch.length;
          } else {
            errors.add('${_languageProvider?.translate("batch_upload_failed") ?? "批次上传失败"}: ${response['message']}');
          }
        } catch (e) {
          errors.add('${_languageProvider?.translate("batch_upload_error") ?? "批次上传异常"}: $e');
        }
      }

      await _logSync(
        syncType: 'Upload',
        tableName: 'RawDataCollectionRecord',
        recordCount: uploadedCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return TableSyncResult(uploadedCount: uploadedCount, errors: errors);
    } catch (e) {
      return TableSyncResult(
          uploadedCount: uploadedCount, errors: [e.toString()]);
    }
  }

  /// API: 批量上传原始数据采集记录
  Future<Map<String, dynamic>> _apiUploadRawCollectionBatch(
    List<RawDataCollectionRecordEntity> records,
    String? userName,
  ) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/rawCollection/upload');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'Records': records.map((r) => _convertToServerFormat(r.toMap())).toList(),
            'SyncRequest': {
              'UserName': userName,
              'DeviceId': devId,
            },
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("upload_failed") ?? "上传失败"}: ${response.statusCode}');
    }
  }

  /// 上传巡检记录
  Future<TableSyncResult> _uploadInspectionRecords(String? userName) async {
    final startTime = DateTime.now();
    int uploadedCount = 0;
    List<String> errors = [];

    try {
      final records = await db.getUnsyncedInspectionRecords(userName);

      if (records.isEmpty) {
        return TableSyncResult(uploadedCount: 0, errors: []);
      }

      const batchSize = 30; // 巡检记录数据量较大，减小批次
      for (var i = 0; i < records.length; i += batchSize) {
        final batch = records.skip(i).take(batchSize).toList();

        // 加载完整数据
        for (var record in batch) {
          record.points = await db.getDataInspectionPointsById(record.uid);
        }

        try {
          final response = await _apiUploadInspectionBatch(batch, userName);

          if (response['success'] == true) {
            for (var record in batch) {
              await db.markInspectionRecordAsSynced(
                record.uid,
                response['serverTime'],
              );
            }
            uploadedCount += batch.length;
          } else {
            errors.add('${_languageProvider?.translate("batch_upload_failed") ?? "批次上传失败"}: ${response['message']}');
          }
        } catch (e) {
          errors.add('${_languageProvider?.translate("batch_upload_error") ?? "批次上传异常"}: $e');
        }
      }

      await _logSync(
        syncType: 'Upload',
        tableName: 'DataInspectionRecord',
        recordCount: uploadedCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return TableSyncResult(uploadedCount: uploadedCount, errors: errors);
    } catch (e) {
      return TableSyncResult(
          uploadedCount: uploadedCount, errors: [e.toString()]);
    }
  }

  /// API: 批量上传巡检记录
  Future<Map<String, dynamic>> _apiUploadInspectionBatch(
    List<DataInspectionRecordEntity> records,
    String? userName,
  ) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/inspection/upload');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'Records': records.map((r) => _convertToServerFormat(r.toMap())).toList(),
            'SyncRequest': {
              'UserName': userName,
              'DeviceId': devId,
            },
          }),
        )
        .timeout(const Duration(seconds: 120)); // 巡检数据较大，延长超时

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("upload_failed") ?? "上传失败"}: ${response.statusCode}');
    }
  }

  /// 下载数据采集记录
  Future<TableSyncResult> _downloadCollectionRecords(String? userName) async {
    final startTime = DateTime.now();
    int downloadedCount = 0;
    List<String> errors = [];

    try {
      // 获取最后同步时间
      final lastSyncTime = await db.getLastSyncTime(
        'DataCollectionRecord',
        'Download',
      );

      int page = 0;
      bool hasMore = true;
      const pageSize = 50;

      while (hasMore) {
        try {
          // 1. 获取ID列表
          final idsResponse = await _apiFetchCollectionIds(
            userName: userName,
            lastSyncTime: lastSyncTime,
            page: page,
            pageSize: pageSize,
          );

          if (idsResponse['success'] != true) {
            errors.add('${_languageProvider?.translate("fetch_ids_failed") ?? "获取ID列表失败"}: ${idsResponse['message']}');
            break;
          }

          final ids = List<String>.from(idsResponse['data'] ?? []);
          hasMore = idsResponse['hasMore'] == true;

          if (ids.isEmpty) break;

          // 2. 根据ID获取详细数据
          final detailsResponse = await _apiFetchCollectionDetails(ids);

          if (detailsResponse['success'] == true) {
            final records = (detailsResponse['data'] as List)
                .map((json) => DataCollectionRecordEntity.fromMap(
                    _convertFromServerFormat(json)))
                .toList();

            // 3. 保存到本地数据库
            await db.syncCollectionRecordsFromServer(records);
            downloadedCount += records.length;
          } else {
            errors.add('${_languageProvider?.translate("fetch_details_failed") ?? "获取详情失败"}: ${detailsResponse['message']}');
          }

          page++;
        } catch (e) {
          errors.add('${_languageProvider?.translate("download_page_failed") ?? "下载第"}$page${_languageProvider?.translate("page_failed") ?? "页失败"}: $e');
          break;
        }
      }

      await _logSync(
        syncType: 'Download',
        tableName: 'DataCollectionRecord',
        recordCount: downloadedCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return TableSyncResult(downloadedCount: downloadedCount, errors: errors);
    } catch (e) {
      return TableSyncResult(
          downloadedCount: downloadedCount, errors: [e.toString()]);
    }
  }

  /// API: 获取数据采集记录ID列表
  Future<Map<String, dynamic>> _apiFetchCollectionIds({
    String? userName,
    DateTime? lastSyncTime,
    int page = 0,
    int pageSize = 50,
  }) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/collection/getIds');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'LastSyncTime': lastSyncTime?.toIso8601String(),
            'Page': page,
            'PageSize': pageSize,
            'UserName': userName,
            'DeviceId': devId,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("request_failed") ?? "请求失败"}: ${response.statusCode}');
    }
  }

  /// API: 根据ID列表获取数据采集记录详情
  Future<Map<String, dynamic>> _apiFetchCollectionDetails(
      List<String> ids) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/collection/getByIds');

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode(ids),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("request_failed") ?? "请求失败"}: ${response.statusCode}');
    }
  }

  /// 下载原始数据采集记录
  Future<TableSyncResult> _downloadRawCollectionRecords(
      String? userName) async {
    final startTime = DateTime.now();
    int downloadedCount = 0;
    List<String> errors = [];

    try {
      final lastSyncTime = await db.getLastSyncTime(
        'RawDataCollectionRecord',
        'Download',
      );

      int page = 0;
      bool hasMore = true;
      const pageSize = 50;

      while (hasMore) {
        try {
          final idsResponse = await _apiFetchRawCollectionIds(
            userName: userName,
            lastSyncTime: lastSyncTime,
            page: page,
            pageSize: pageSize,
          );

          if (idsResponse['success'] != true) {
            errors.add('${_languageProvider?.translate("fetch_ids_failed") ?? "获取ID列表失败"}: ${idsResponse['message']}');
            break;
          }

          final ids = List<String>.from(idsResponse['data'] ?? []);
          hasMore = idsResponse['hasMore'] == true;

          if (ids.isEmpty) break;

          final detailsResponse = await _apiFetchRawCollectionDetails(ids);

          if (detailsResponse['success'] == true) {
            final records = (detailsResponse['data'] as List)
                .map((json) => RawDataCollectionRecordEntity.fromMap(
                    _convertFromServerFormat(json)))
                .toList();

            await db.syncRawCollectionRecordsFromServer(records);
            downloadedCount += records.length;
          } else {
            errors.add('${_languageProvider?.translate("fetch_details_failed") ?? "获取详情失败"}: ${detailsResponse['message']}');
          }

          page++;
        } catch (e) {
          errors.add('${_languageProvider?.translate("download_page_failed") ?? "下载第"}$page${_languageProvider?.translate("page_failed") ?? "页失败"}: $e');
          break;
        }
      }

      await _logSync(
        syncType: 'Download',
        tableName: 'RawDataCollectionRecord',
        recordCount: downloadedCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return TableSyncResult(downloadedCount: downloadedCount, errors: errors);
    } catch (e) {
      return TableSyncResult(
          downloadedCount: downloadedCount, errors: [e.toString()]);
    }
  }

  /// API: 获取原始数据采集记录ID列表
  Future<Map<String, dynamic>> _apiFetchRawCollectionIds({
    String? userName,
    DateTime? lastSyncTime,
    int page = 0,
    int pageSize = 50,
  }) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/rawCollection/getIds');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'LastSyncTime': lastSyncTime?.toIso8601String(),
            'Page': page,
            'PageSize': pageSize,
            'UserName': userName,
            'DeviceId': devId,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("request_failed") ?? "请求失败"}: ${response.statusCode}');
    }
  }

  /// API: 根据ID列表获取原始数据采集记录详情
  Future<Map<String, dynamic>> _apiFetchRawCollectionDetails(
      List<String> ids) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/rawCollection/getByIds');

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode(ids),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("request_failed") ?? "请求失败"}: ${response.statusCode}');
    }
  }

  /// 下载巡检记录
  Future<TableSyncResult> _downloadInspectionRecords(String? userName) async {
    final startTime = DateTime.now();
    int downloadedCount = 0;
    List<String> errors = [];

    try {
      final lastSyncTime = await db.getLastSyncTime(
        'DataInspectionRecord',
        'Download',
      );

      int page = 0;
      bool hasMore = true;
      const pageSize = 30;

      while (hasMore) {
        try {
          final idsResponse = await _apiFetchInspectionIds(
            userName: userName,
            lastSyncTime: lastSyncTime,
            page: page,
            pageSize: pageSize,
          );

          if (idsResponse['success'] != true) {
            errors.add('${_languageProvider?.translate("fetch_ids_failed") ?? "获取ID列表失败"}: ${idsResponse['message']}');
            break;
          }

          final ids = List<String>.from(idsResponse['data'] ?? []);
          hasMore = idsResponse['hasMore'] == true;

          if (ids.isEmpty) break;

          final detailsResponse = await _apiFetchInspectionDetails(ids);

          if (detailsResponse['success'] == true) {
            final records = (detailsResponse['data'] as List)
                .map((json) => DataInspectionRecordEntity.fromMap(
                    _convertFromServerFormat(json)))
                .toList();

            await db.syncInspectionRecordsFromServer(records);
            downloadedCount += records.length;
          } else {
            errors.add('${_languageProvider?.translate("fetch_details_failed") ?? "获取详情失败"}: ${detailsResponse['message']}');
          }

          page++;
        } catch (e) {
          errors.add('${_languageProvider?.translate("download_page_failed") ?? "下载第"}$page${_languageProvider?.translate("page_failed") ?? "页失败"}: $e');
          break;
        }
      }

      await _logSync(
        syncType: 'Download',
        tableName: 'DataInspectionRecord',
        recordCount: downloadedCount,
        status: errors.isEmpty ? 'Success' : 'Partial',
        errorMessage: errors.isNotEmpty ? errors.join('; ') : null,
        userName: userName,
        durationMs: DateTime.now().difference(startTime).inMilliseconds,
      );

      return TableSyncResult(downloadedCount: downloadedCount, errors: errors);
    } catch (e) {
      return TableSyncResult(
          downloadedCount: downloadedCount, errors: [e.toString()]);
    }
  }

  /// API: 获取巡检记录ID列表
  Future<Map<String, dynamic>> _apiFetchInspectionIds({
    String? userName,
    DateTime? lastSyncTime,
    int page = 0,
    int pageSize = 30,
  }) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/inspection/getIds');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'LastSyncTime': lastSyncTime?.toIso8601String(),
            'Page': page,
            'PageSize': pageSize,
            'UserName': userName,
            'DeviceId': devId,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("request_failed") ?? "请求失败"}: ${response.statusCode}');
    }
  }

  /// API: 根据ID列表获取巡检记录详情
  Future<Map<String, dynamic>> _apiFetchInspectionDetails(
      List<String> ids) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/inspection/getByIds');

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode(ids),
        )
        .timeout(const Duration(seconds: 90));

    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('${_languageProvider?.translate("request_failed") ?? "请求失败"}: ${response.statusCode}');
    }
  }

  /// 从服务器同步删除记录
  Future<void> _syncDeletedRecordsFromServer(String? userName) async {
    try {
      // 获取各类型的删除记录ID
      final collectionDeleted =
          await _apiFetchDeletedIds('collection', userName);
      final rawCollectionDeleted =
          await _apiFetchDeletedIds('rawCollection', userName);
      final inspectionDeleted =
          await _apiFetchDeletedIds('inspection', userName);

      // 在本地标记删除
      if (collectionDeleted.isNotEmpty) {
        await db.syncDeletedCollectionRecords(collectionDeleted);
      }
      if (rawCollectionDeleted.isNotEmpty) {
        await db.syncDeletedRawCollectionRecords(rawCollectionDeleted);
      }
      if (inspectionDeleted.isNotEmpty) {
        await db.syncDeletedInspectionRecords(inspectionDeleted);
      }
    } catch (e) {
      debugPrint('同步删除记录失败: $e');
    }
  }

  /// API: 获取已删除的记录ID列表
  Future<List<String>> _apiFetchDeletedIds(
      String type, String? userName) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/dataSync/$type/getDeletedIds');
    final lastSyncTime = await db.getLastSyncTime(
      type == 'collection'
          ? 'DataCollectionRecord'
          : type == 'rawCollection'
              ? 'RawDataCollectionRecord'
              : 'DataInspectionRecord',
      'Download',
    );
    final devId = await deviceId;

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Authorization': 'Bearer ${_userProvider?.token}',
            },
            body: jsonEncode({
              'LastSyncTime': lastSyncTime?.toIso8601String(),
              'UserName': userName,
              'DeviceId': devId,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final result = jsonDecode(utf8.decode(response.bodyBytes));
        if (result['success'] == true) {
          return List<String>.from(result['data'] ?? []);
        }
      }
    } catch (e) {
      debugPrint('获取删除记录ID失败: $e');
    }
    return [];
  }

  /// 通知服务器删除记录
  Future<void> _notifyServerDeletedRecords(List<String> uids) async {
    // 可以根据需要实现批量删除通知API
    // 目前服务器端会通过 getDeletedIds 接口获取删除记录
    debugPrint('本地删除的记录UID: $uids');
  }

  /// 记录同步日志
  Future<void> _logSync({
    required String syncType,
    required String tableName,
    required int recordCount,
    required String status,
    String? errorMessage,
    String? userName,
    required int durationMs,
    String? details,
  }) async {
    final log = SyncLogEntity(
      uid: const Uuid().v4(),
      syncTime: DateTime.now(),
      syncType: syncType,
      tableName: tableName,
      recordCount: recordCount,
      status: status,
      errorMessage: errorMessage,
      userName: userName,
      deviceId: await deviceId,
      durationMs: durationMs,
      details: details,
    );

    await db.insertSyncLog(log);
  }

  /// 获取同步摘要信息
  Future<List<SyncSummary>> getSyncSummary({String? userName}) async {
    try {
      final url =
          Uri.parse('${AppConfig.instance.urlServer}/api/dataSync/summary');
      final response = await http
          .get(
            url.replace(
                queryParameters: userName != null ? {'userName': userName} : null),
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Authorization': 'Bearer ${_userProvider?.token}',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final result = jsonDecode(utf8.decode(response.bodyBytes));
        if (result['success'] == true) {
          return (result['data'] as List)
              .map((json) => SyncSummary.fromJson(json))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('获取同步摘要失败: $e');
    }
    return [];
  }

  /// 获取同步统计信息
  Future<Map<String, dynamic>> getSyncStats({String? userName}) async {
    try {
      final localStats = await db.getSyncStats(userName: userName);
      final serverSummary = await getSyncSummary(userName: userName);

      return {
        'local': localStats,
        'server': serverSummary,
      };
    } catch (e) {
      debugPrint('获取同步统计失败: $e');
      return {};
    }
  }

  /// 转换为服务器格式（处理字段名大小写）
  Map<String, dynamic> _convertToServerFormat(Map<String, dynamic> data) {
    final result = <String, dynamic>{};
    data.forEach((key, value) {
      // 将 dart 的驼峰命名转换为 C# 的 PascalCase
      final serverKey = key[0].toUpperCase() + key.substring(1);
      
      if (value is List) {
        result[serverKey] = value.map((item) {
          if (item is Map<String, dynamic>) {
            return _convertToServerFormat(item);
          }
          return item;
        }).toList();
      } else if (value is Map<String, dynamic>) {
        result[serverKey] = _convertToServerFormat(value);
      } else {
        result[serverKey] = value;
      }
    });
    return result;
  }

  /// 转换为客户端格式（处理字段名大小写）
  Map<String, dynamic> _convertFromServerFormat(Map<String, dynamic> data) {
    final result = <String, dynamic>{};
    data.forEach((key, value) {
      // 将 C# 的 PascalCase 转换为 dart 的驼峰命名
      final clientKey = key[0].toLowerCase() + key.substring(1);
      
      if (value is List) {
        result[clientKey] = value.map((item) {
          if (item is Map<String, dynamic>) {
            return _convertFromServerFormat(item);
          }
          return item;
        }).toList();
      } else if (value is Map<String, dynamic>) {
        result[clientKey] = _convertFromServerFormat(value);
      } else {
        result[clientKey] = value;
      }
    });
    return result;
  }
}

/// 同步结果
class SyncResult {
  final bool success;
  final String message;
  final int? uploadedCount;
  final int? downloadedCount;
  final List<String> errors;

  SyncResult({
    required this.success,
    required this.message,
    this.uploadedCount,
    this.downloadedCount,
    this.errors = const [],
  });
}

/// 表同步结果
class TableSyncResult {
  final int uploadedCount;
  final int downloadedCount;
  final List<String> errors;

  TableSyncResult({
    this.uploadedCount = 0,
    this.downloadedCount = 0,
    this.errors = const [],
  });
}

/// 同步摘要
class SyncSummary {
  final String tableName;
  final int totalCount;
  final int newCount;
  final int updatedCount;
  final int deletedCount;
  final DateTime? lastSyncTime;

  SyncSummary({
    required this.tableName,
    required this.totalCount,
    required this.newCount,
    required this.updatedCount,
    required this.deletedCount,
    this.lastSyncTime,
  });

  factory SyncSummary.fromJson(Map<String, dynamic> json) {
    return SyncSummary(
      tableName: json['tableName'] ?? json['TableName'] ?? '',
      totalCount: json['totalCount'] ?? json['TotalCount'] ?? 0,
      newCount: json['newCount'] ?? json['NewCount'] ?? 0,
      updatedCount: json['updatedCount'] ?? json['UpdatedCount'] ?? 0,
      deletedCount: json['deletedCount'] ?? json['DeletedCount'] ?? 0,
      lastSyncTime: json['lastSyncTime'] != null || json['LastSyncTime'] != null
          ? DateTime.tryParse(json['lastSyncTime'] ?? json['LastSyncTime'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'tableName': tableName,
      'totalCount': totalCount,
      'newCount': newCount,
      'updatedCount': updatedCount,
      'deletedCount': deletedCount,
      'lastSyncTime': lastSyncTime?.toIso8601String(),
    };
  }
}