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

/// 数据同步服务
class DataSyncService {
  UserProvider? _userProvider;

  static final DataSyncService _instance = DataSyncService._internal();
  factory DataSyncService() => _instance;
  DataSyncService._internal();

  final AppDatabase db = AppDatabase();

  Timer? _uploadTimer;
  Timer? _downloadTimer;
  bool _isSyncing = false;
  String? _deviceId;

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

  /// 初始化同步服务（应用启动时调用）
  Future<void> initialize(
      {String? userName, UserProvider? userProvider}) async {
    _userProvider = userProvider;
    debugPrint('初始化数据同步服务...');

    // 启动时立即执行一次下载同步
    await syncDownloadFromServer(userName: userName, showProgress: false);

    // 启动定时上传任务（每10分钟）
    _startUploadTimer(userName);

    // 清理超过30天的同步日志
    await db.clearOldSyncLogs(days: 30);
  }

  /// 停止同步服务
  void dispose() {
    _uploadTimer?.cancel();
    _downloadTimer?.cancel();
    _uploadTimer = null;
    _downloadTimer = null;
  }

  /// 启动定时上传任务
  void _startUploadTimer(String? userName) {
    _uploadTimer?.cancel();
    _uploadTimer = Timer.periodic(
      const Duration(minutes: 10),
      (timer) async {
        if (!_isSyncing) {
          await syncUploadToServer(userName: userName, showProgress: false);
        }
      },
    );
  }

  /// 手动触发：上传数据到服务器
  Future<SyncResult> syncUploadToServer({
    String? userName,
    bool showProgress = true,
    Function(String)? onProgress,
  }) async {
    if (_isSyncing) {
      return SyncResult(
        success: false,
        message: '同步正在进行中，请稍候...',
      );
    }

    _isSyncing = true;
    final startTime = DateTime.now();
    final results = <String, int>{};
    final errors = <String>[];

    try {
      onProgress?.call('正在上传数据采集记录...');

      // 1. 上传数据采集记录
      final collectionResult = await _uploadCollectionRecords(userName);
      results['DataCollectionRecord'] = collectionResult.uploadedCount;
      if (collectionResult.errors.isNotEmpty) {
        errors.addAll(collectionResult.errors);
      }

      onProgress?.call('正在上传原始数据采集记录...');

      // 2. 上传原始数据采集记录
      final rawCollectionResult = await _uploadRawCollectionRecords(userName);
      results['RawDataCollectionRecord'] = rawCollectionResult.uploadedCount;
      if (rawCollectionResult.errors.isNotEmpty) {
        errors.addAll(rawCollectionResult.errors);
      }

      onProgress?.call('正在上传巡检记录...');

      // 3. 上传巡检记录
      final inspectionResult = await _uploadInspectionRecords(userName);
      results['DataInspectionRecord'] = inspectionResult.uploadedCount;
      if (inspectionResult.errors.isNotEmpty) {
        errors.addAll(inspectionResult.errors);
      }

      // 4. 同步删除记录
      onProgress?.call('正在同步删除记录...');
      final deletedUids = await db.getUnsyncedDeletedRecordUids(userName);
      if (deletedUids.isNotEmpty) {
        await _notifyServerDeletedRecords(deletedUids);
        await db.markRecordsAsSynced(deletedUids);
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

      return SyncResult(
        success: errors.isEmpty,
        message: errors.isEmpty
            ? '成功上传 $totalCount 条记录'
            : '部分上传失败: ${errors.length} 个错误',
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
        message: '上传失败: $e',
      );
    } finally {
      _isSyncing = false;
    }
  }

  /// 手动触发：从服务器下载数据
  Future<SyncResult> syncDownloadFromServer({
    String? userName,
    bool showProgress = true,
    Function(String)? onProgress,
  }) async {
    if (_isSyncing) {
      return SyncResult(
        success: false,
        message: '同步正在进行中，请稍候...',
      );
    }

    _isSyncing = true;
    final startTime = DateTime.now();
    final results = <String, int>{};
    final errors = <String>[];

    try {
      // 1. 下载数据采集记录
      onProgress?.call('正在下载数据采集记录...');
      final collectionResult = await _downloadCollectionRecords(userName);
      results['DataCollectionRecord'] = collectionResult.downloadedCount;
      if (collectionResult.errors.isNotEmpty) {
        errors.addAll(collectionResult.errors);
      }

      // 2. 下载原始数据采集记录
      onProgress?.call('正在下载原始数据采集记录...');
      final rawCollectionResult = await _downloadRawCollectionRecords(userName);
      results['RawDataCollectionRecord'] = rawCollectionResult.downloadedCount;
      if (rawCollectionResult.errors.isNotEmpty) {
        errors.addAll(rawCollectionResult.errors);
      }

      // 3. 下载巡检记录
      onProgress?.call('正在下载巡检记录...');
      final inspectionResult = await _downloadInspectionRecords(userName);
      results['DataInspectionRecord'] = inspectionResult.downloadedCount;
      if (inspectionResult.errors.isNotEmpty) {
        errors.addAll(inspectionResult.errors);
      }

      // 4. 同步删除记录
      onProgress?.call('正在同步删除记录...');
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

      return SyncResult(
        success: errors.isEmpty,
        message: errors.isEmpty
            ? '成功下载 $totalCount 条记录'
            : '部分下载失败: ${errors.length} 个错误',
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
        message: '下载失败: $e',
      );
    } finally {
      _isSyncing = false;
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

      // 分批上传（每批100条）
      const batchSize = 100;
      for (var i = 0; i < records.length; i += batchSize) {
        final batch = records.skip(i).take(batchSize).toList();

        // 为每条记录加载关联的 packets
        for (var record in batch) {
          record.packets = await db.getDataCollectionPacketsById(record.uid);
        }

        try {
          final response = await _uploadCollectionBatch(batch, userName);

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
            errors.add('批次上传失败: ${response['message']}');
          }
        } catch (e) {
          errors.add('批次上传异常: $e');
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

  /// 批量上传数据采集记录到服务器
  Future<Map<String, dynamic>> _uploadCollectionBatch(
    List<DataCollectionRecordEntity> records,
    String? userName,
  ) async {
    final url =
        Uri.parse('${AppConfig.instance.urlServer}/api/sync/collection/upload');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'records': records.map((r) => r.toMap()).toList(),
            'syncRequest': {
              'userName': userName,
              'deviceId': devId,
            },
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('上传失败: ${response.statusCode}');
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

      const batchSize = 100;
      for (var i = 0; i < records.length; i += batchSize) {
        final batch = records.skip(i).take(batchSize).toList();

        for (var record in batch) {
          record.packets = await db.getRawDataCollectionPacketsById(record.uid);
        }

        try {
          final response = await _uploadRawCollectionBatch(batch, userName);

          if (response['success'] == true) {
            for (var record in batch) {
              await db.markRawCollectionRecordAsSynced(
                record.uid,
                response['serverTime'],
              );
            }
            uploadedCount += batch.length;
          } else {
            errors.add('批次上传失败: ${response['message']}');
          }
        } catch (e) {
          errors.add('批次上传异常: $e');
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

  Future<Map<String, dynamic>> _uploadRawCollectionBatch(
    List<RawDataCollectionRecordEntity> records,
    String? userName,
  ) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/sync/rawCollection/upload');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'records': records.map((r) => r.toMap()).toList(),
            'syncRequest': {
              'userName': userName,
              'deviceId': devId,
            },
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('上传失败: ${response.statusCode}');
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

      const batchSize = 50; // 巡检记录数据量较大，减小批次
      for (var i = 0; i < records.length; i += batchSize) {
        final batch = records.skip(i).take(batchSize).toList();

        // 加载完整数据
        for (var record in batch) {
          record.points = await db.getDataInspectionPointsById(record.uid);
        }

        try {
          final response = await _uploadInspectionBatch(batch, userName);

          if (response['success'] == true) {
            for (var record in batch) {
              await db.markInspectionRecordAsSynced(
                record.uid,
                response['serverTime'],
              );
            }
            uploadedCount += batch.length;
          } else {
            errors.add('批次上传失败: ${response['message']}');
          }
        } catch (e) {
          errors.add('批次上传异常: $e');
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

  Future<Map<String, dynamic>> _uploadInspectionBatch(
    List<DataInspectionRecordEntity> records,
    String? userName,
  ) async {
    final url =
        Uri.parse('${AppConfig.instance.urlServer}/api/sync/inspection/upload');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'records': records.map((r) => r.toMap()).toList(),
            'syncRequest': {
              'userName': userName,
              'deviceId': devId,
            },
          }),
        )
        .timeout(const Duration(seconds: 120)); // 巡检数据较大，延长超时时间

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('上传失败: ${response.statusCode}');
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

      while (hasMore) {
        try {
          // 1. 获取ID列表
          final idsResponse = await _fetchCollectionIds(
            userName: userName,
            lastSyncTime: lastSyncTime,
            page: page,
          );

          if (idsResponse['success'] != true) {
            errors.add('获取ID列表失败: ${idsResponse['message']}');
            break;
          }

          final ids = List<String>.from(idsResponse['data'] ?? []);
          hasMore = idsResponse['hasMore'] == true;

          if (ids.isEmpty) break;

          // 2. 根据ID获取详细数据
          final detailsResponse = await _fetchCollectionDetails(ids);

          if (detailsResponse['success'] == true) {
            final records = (detailsResponse['data'] as List)
                .map((json) => DataCollectionRecordEntity.fromMap(json))
                .toList();

            // 3. 保存到本地数据库
            await db.syncCollectionRecordsFromServer(records);
            downloadedCount += records.length;
          } else {
            errors.add('获取详情失败: ${detailsResponse['message']}');
          }

          page++;
        } catch (e) {
          errors.add('下载第$page页失败: $e');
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

  Future<Map<String, dynamic>> _fetchCollectionIds({
    String? userName,
    DateTime? lastSyncTime,
    int page = 0,
    int pageSize = 100,
  }) async {
    final url =
        Uri.parse('${AppConfig.instance.urlServer}/api/sync/collection/getIds');
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'lastSyncTime': lastSyncTime?.toIso8601String(),
            'page': page,
            'pageSize': pageSize,
            'userName': userName,
            'deviceId': devId,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('请求失败: ${response.statusCode}');
    }
  }

  Future<Map<String, dynamic>> _fetchCollectionDetails(List<String> ids) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/sync/collection/getByIds');

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode(ids),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('请求失败: ${response.statusCode}');
    }
  }

  /// 下载原始数据采集记录（实现类似）
  Future<TableSyncResult> _downloadRawCollectionRecords(
      String? userName) async {
    // 实现与 _downloadCollectionRecords 类似，只是API端点不同
    // ...省略重复代码
    return TableSyncResult(downloadedCount: 0, errors: []);
  }

  /// 下载巡检记录（实现类似）
  Future<TableSyncResult> _downloadInspectionRecords(String? userName) async {
    // 实现与 _downloadCollectionRecords 类似
    // ...省略重复代码
    return TableSyncResult(downloadedCount: 0, errors: []);
  }

  /// 从服务器同步删除记录
  Future<void> _syncDeletedRecordsFromServer(String? userName) async {
    try {
      // 获取各类型的删除记录ID
      final collectionDeleted = await _fetchDeletedIds('collection', userName);
      final rawCollectionDeleted =
          await _fetchDeletedIds('rawCollection', userName);
      final inspectionDeleted = await _fetchDeletedIds('inspection', userName);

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

  Future<List<String>> _fetchDeletedIds(String type, String? userName) async {
    final url = Uri.parse(
        '${AppConfig.instance.urlServer}/api/sync/$type/getDeletedIds');
    final lastSyncTime = await db.getLastSyncTime(
      type == 'collection'
          ? 'DataCollectionRecord'
          : type == 'rawCollection'
              ? 'RawDataCollectionRecord'
              : 'DataInspectionRecord',
      'Download',
    );
    final devId = await deviceId;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${_userProvider?.token}',
          },
          body: jsonEncode({
            'lastSyncTime': lastSyncTime?.toIso8601String(),
            'userName': userName,
            'deviceId': devId,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final result = jsonDecode(response.body);
      if (result['success'] == true) {
        return List<String>.from(result['data'] ?? []);
      }
    }
    return [];
  }

  /// 通知服务器删除记录
  Future<void> _notifyServerDeletedRecords(List<String> uids) async {
    // 实现向服务器发送删除通知的逻辑
    // ...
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
      final url = Uri.parse('${AppConfig.instance.urlServer}/api/sync/summary');
      final response = await http.get(
        url.replace(queryParameters: {'userName': userName}),
        headers: {'Authorization': 'Bearer ${_userProvider?.token}'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final result = jsonDecode(response.body);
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
