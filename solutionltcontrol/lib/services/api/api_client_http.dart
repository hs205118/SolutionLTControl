import 'dart:convert';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/services/api/paged_response.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:uuid/uuid.dart';

import '../../config/app_config.dart';
import '../../config/user_provider.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../data/entity/raw_data_collection_record_entity.dart';
import 'api_response.dart';

class ApiClientHttp {
  String? _deviceId;
  final UserProvider _userProvider;

  ApiClientHttp(this._userProvider);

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

  /// 通用上传模板方法
  Future<UploadResponse> uploadRecords<T>({
    required String endpoint,
    required List<T> records,
    required Map<String, dynamic> Function(T) toMap,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    try {
      final url = Uri.parse('${AppConfig.instance.urlServer}$endpoint');
      final devId = await deviceId;
      String strBody = jsonEncode({
        'Records':
            records.map((r) => _convertToServerFormat(toMap(r))).toList(),
        'SyncRequest': {
          'UserName': _userProvider.userCode,
          'DeviceId': devId,
        },
      });
      debugPrint("SendBody:$strBody");
      final response = await http
          .post(url,
              headers: {
                'Content-Type': 'application/json; charset=UTF-8',
                'Authorization': 'Bearer ${_userProvider.token}',
              },
              body: strBody)
          .timeout(timeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(utf8.decode(response.bodyBytes));
        return UploadResponse.fromJson(json);
      } else {
        throw Exception('上传失败: HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('上传记录失败: $e');
      return UploadResponse(
        success: false,
        message: '上传失败: $e',
      );
    }
  }

  /// 通用下载模板方法
  Future<PagedResponse<T>> downloadRecords<T>({
    required String endpoint,
    required T Function(Map<String, dynamic>) fromJson,
    String? lastSyncTime,
    int page = 0,
    int pageSize = 100,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      final url = Uri.parse('${AppConfig.instance.urlServer}$endpoint');
      final devId = await deviceId;

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Authorization': 'Bearer ${_userProvider.token}',
            },
            body: jsonEncode({
              'LastSyncTime': lastSyncTime,
              'Page': page,
              'PageSize': pageSize,
              'UserName': _userProvider.userCode,
              'DeviceId': devId,
            }),
          )
          .timeout(timeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(utf8.decode(response.bodyBytes));
        return PagedResponse<T>.fromJson(json, fromJson);
      } else {
        throw Exception('下载失败: HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('下载记录失败: $e');
      return PagedResponse<T>(
        success: false,
        message: '下载失败: $e',
      );
    }
  }

  /// 上传数据采集记录
  Future<UploadResponse> uploadCollectionRecords(
      List<DataCollectionRecordEntity> records) {
    return uploadRecords<DataCollectionRecordEntity>(
      endpoint: '/api/dataSync/collection/upload',
      records: records,
      toMap: (r) => r.toMap(false),
    );
  }

  /// 上传原始数据采集记录
  Future<UploadResponse> uploadRawCollectionRecords(
      List<RawDataCollectionRecordEntity> records) {
    return uploadRecords<RawDataCollectionRecordEntity>(
      endpoint: '/api/dataSync/rawCollection/upload',
      records: records,
      toMap: (r) => r.toMap(false),
    );
  }

  /// 上传巡检记录
  Future<UploadResponse> uploadInspectionRecords(
      List<DataInspectionRecordEntity> records) {
    return uploadRecords<DataInspectionRecordEntity>(
      endpoint: '/api/dataSync/inspection/upload',
      records: records,
      toMap: (r) => r.toMap(false),
      timeout: const Duration(seconds: 120), // 巡检数据较大
    );
  }

  /// 下载数据采集记录
  Future<PagedResponse<DataCollectionRecordEntity>> downloadCollectionRecords({
    String? lastSyncTime,
    int page = 0,
    int pageSize = 100,
  }) {
    return downloadRecords<DataCollectionRecordEntity>(
      endpoint: '/api/dataSync/collection/download',
      fromJson: (json) => DataCollectionRecordEntity.fromMap(json),
      lastSyncTime: lastSyncTime,
      page: page,
      pageSize: pageSize,
    );
  }

  /// 下载原始数据采集记录
  Future<PagedResponse<RawDataCollectionRecordEntity>>
      downloadRawCollectionRecords({
    String? lastSyncTime,
    int page = 0,
    int pageSize = 100,
  }) {
    return downloadRecords<RawDataCollectionRecordEntity>(
      endpoint: '/api/dataSync/rawCollection/download',
      fromJson: (json) => RawDataCollectionRecordEntity.fromMap(json),
      lastSyncTime: lastSyncTime,
      page: page,
      pageSize: pageSize,
    );
  }

  /// 下载巡检记录
  Future<PagedResponse<DataInspectionRecordEntity>> downloadInspectionRecords({
    String? lastSyncTime,
    int page = 0,
    int pageSize = 100,
  }) {
    return downloadRecords<DataInspectionRecordEntity>(
      endpoint: '/api/dataSync/inspection/download',
      fromJson: (json) => DataInspectionRecordEntity.fromMap(json),
      lastSyncTime: lastSyncTime,
      page: page,
      pageSize: pageSize,
    );
  }

  /// 下载已删除记录ID列表
  Future<PagedResponse<String>> downloadDeletedRecordIds({
    String? lastSyncTime,
    int page = 0,
    int pageSize = 100,
  }) async {
    try {
      final url = Uri.parse(
          '${AppConfig.instance.urlServer}/api/dataSync/getDeletedIds');
      final devId = await deviceId;

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Authorization': 'Bearer ${_userProvider.token}',
            },
            body: jsonEncode({
              'LastSyncTime': lastSyncTime,
              'Page': page,
              'PageSize': pageSize,
              'UserName': _userProvider.userCode,
              'DeviceId': devId,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final json = jsonDecode(utf8.decode(response.bodyBytes));
        final data = json['data'] as Map<String, dynamic>?;
        final uidsList = data?['uids'] as List?;

        return PagedResponse<String>(
          success: json['success'] as bool? ?? false,
          message: json['message'] as String? ?? '',
          records: uidsList?.map((e) => e.toString()).toList() ?? [],
          totalCount: data?['totalCount'] as int? ?? 0,
          page: data?['page'] as int? ?? 0,
          pageSize: data?['pageSize'] as int? ?? 100,
          hasMore: data?['hasMore'] as bool? ?? false,
        );
      } else {
        throw Exception('下载删除记录失败: HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('下载删除记录失败: $e');
      return PagedResponse<String>(
        success: false,
        message: '下载失败: $e',
      );
    }
  }

  /// 通知服务器删除记录
  Future<ApiResponse<void>> notifyServerDeletions(List<String> uids) async {
    try {
      final url = Uri.parse(
          '${AppConfig.instance.urlServer}/api/dataSync/notifyDeletions');
      final devId = await deviceId;

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Authorization': 'Bearer ${_userProvider.token}',
            },
            body: jsonEncode({
              'Uids': uids,
              'UserName': _userProvider.userCode,
              'DeviceId': devId,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final json = jsonDecode(utf8.decode(response.bodyBytes));
        return ApiResponse<void>.fromJson(json, null);
      } else {
        throw Exception('通知删除失败: HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('通知删除失败: $e');
      return ApiResponse<void>(
        success: false,
        message: '通知删除失败: $e',
      );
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
}
