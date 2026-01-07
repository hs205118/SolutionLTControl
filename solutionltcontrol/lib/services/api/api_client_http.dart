import 'dart:async';
import 'dart:convert';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/core/utils/error_handler.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';
import 'package:solutionltcontrol/services/api/paged_response.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:uuid/uuid.dart';

import '../../config/app_config.dart';
import '../../config/user_provider.dart';
import '../../data/entity/data_collection_record_entity.dart';
import '../../data/entity/data_deleted_record_entity.dart';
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

    _deviceId = await ErrorHandler.safeExecute(
      operation: () async {
        final deviceInfo = DeviceInfoPlugin();
        if (defaultTargetPlatform == TargetPlatform.android) {
          final androidInfo = await deviceInfo.androidInfo;
          return androidInfo.id;
        } else if (defaultTargetPlatform == TargetPlatform.iOS) {
          final iosInfo = await deviceInfo.iosInfo;
          return iosInfo.identifierForVendor ?? const Uuid().v4();
        } else if (defaultTargetPlatform == TargetPlatform.windows) {
          final windowsInfo = await deviceInfo.windowsInfo;
          return windowsInfo.deviceId;
        } else {
          return const Uuid().v4();
        }
      },
      operationName: 'ApiClient.getDeviceId',
      defaultValue: const Uuid().v4(),
    );

    return _deviceId!;
  }

  /// 通用上传模板方法
  Future<UploadResponse> uploadRecords<T>({
    required String endpoint,
    required List<T> records,
    required Map<String, dynamic> Function(T) toMap,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    return await ErrorHandler.safeExecute(
          operation: () async {
            final url = Uri.parse('${AppConfig.instance.urlServer}$endpoint');
            final devId = await deviceId;
            String strBody = jsonEncode({
              'Records':
                  records.map((r) => _convertToServerFormat(toMap(r))).toList(),
              'DeviceId': devId,
            });

            Log.d("API上传请求: $endpoint, 记录数: ${records.length}");

            try {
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
                Log.i("API上传成功: $endpoint");
                return UploadResponse.fromJson(json);
              } else {
                Log.e(
                  'API上传失败: HTTP ${response.statusCode}',
                  error: Exception(response.body),
                );
                throw Exception('上传失败: HTTP ${response.statusCode}');
              }
            } on http.ClientException catch (e, stackTrace) {
              Log.e('HTTP客户端错误', error: e, stackTrace: stackTrace);
              throw Exception('网络连接失败: $e');
            } on TimeoutException catch (e, stackTrace) {
              Log.e('请求超时', error: e, stackTrace: stackTrace);
              throw Exception('请求超时');
            } catch (e, stackTrace) {
              Log.e('API上传失败', error: e, stackTrace: stackTrace);
              rethrow;
            }
          },
          operationName: 'ApiClient.uploadRecords($endpoint)',
          defaultValue: UploadResponse(
            success: false,
            message: '上传失败',
          ),
        ) ??
        UploadResponse(
          success: false,
          message: '上传过程发生未知错误',
        );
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
    return await ErrorHandler.safeExecute(
          operation: () async {
            final url = Uri.parse('${AppConfig.instance.urlServer}$endpoint');
            final devId = await deviceId;

            Log.d("API下载请求: $endpoint, Page: $page, PageSize: $pageSize");

            try {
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
                      'userCode': _userProvider.userCode,
                      'DeviceId': devId,
                    }),
                  )
                  .timeout(timeout);

              if (response.statusCode == 200) {
                //debugPrint(utf8.decode(response.bodyBytes));
                final json = jsonDecode(utf8.decode(response.bodyBytes));
                Log.i("（$endpoint） API下载成功: $endpoint");
                return PagedResponse<T>.fromJson(json, fromJson);
              } else {
                Log.e(
                  'API下载失败: HTTP ${response.statusCode}',
                  error: Exception(response.body),
                );
                throw Exception('下载失败: HTTP ${response.statusCode}');
              }
            } on http.ClientException catch (e, stackTrace) {
              Log.e('HTTP客户端错误', error: e, stackTrace: stackTrace);
              throw Exception('网络连接失败: $e');
            } on TimeoutException catch (e, stackTrace) {
              Log.e('请求超时', error: e, stackTrace: stackTrace);
              throw Exception('请求超时');
            } catch (e, stackTrace) {
              Log.e('API下载失败', error: e, stackTrace: stackTrace);
              rethrow;
            }
          },
          operationName: 'ApiClient.downloadRecords($endpoint)',
          defaultValue: PagedResponse<T>(
            success: false,
            message: '下载失败',
          ),
        ) ??
        PagedResponse<T>(
          success: false,
          message: '下载过程发生未知错误',
        );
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

  /// 上传删除记录
  Future<UploadResponse> uploadDeletedRecords(
      List<DataDeletedRecordEntity> records) {
    return uploadRecords<DataDeletedRecordEntity>(
      endpoint: '/api/dataSync/deletedRecords/upload',
      records: records,
      toMap: (r) => r.toMap(false),
    );
  }

  Future<PagedResponse<T>> downloadData<T extends BaseSyncEntity>(
      {String? lastSyncTime,
      required String strEndPoint,
      required T Function(Map<String, dynamic>) fromJson}) {
    return downloadRecords<T>(
        endpoint: '/api/dataSync/$strEndPoint/download',
        fromJson: fromJson,
        lastSyncTime: lastSyncTime);
  }

  /// 下载删除记录
  Future<PagedResponse<DataDeletedRecordEntity>> downloadDeletedRecords({
    String? lastSyncTime,
  }) {
    return downloadRecords<DataDeletedRecordEntity>(
      endpoint: '/api/dataSync/deletedRecords/download',
      fromJson: (json) => DataDeletedRecordEntity.fromMap(json),
      lastSyncTime: lastSyncTime,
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
              'userCode': _userProvider.userCode,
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
              'userCode': _userProvider.userCode,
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
