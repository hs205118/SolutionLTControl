import 'dart:async';
import 'dart:convert';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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
import 'auth_expiration.dart';

class ApiClientHttp {
  String? _deviceId;
  final UserProvider _userProvider;

  ApiClientHttp(this._userProvider);

  /// 获取设备ID
  Future<String> get deviceId async {
    if (_deviceId != null) return _deviceId!;

    _deviceId = await ErrorHandler.safeExecute(
      operation: () async {
        if (defaultTargetPlatform == TargetPlatform.android) {
          return _loadOrCreateInstallId();
        } else if (defaultTargetPlatform == TargetPlatform.iOS) {
          final deviceInfo = DeviceInfoPlugin();
          final iosInfo = await deviceInfo.iosInfo;
          return iosInfo.identifierForVendor ?? await _loadOrCreateInstallId();
        } else if (defaultTargetPlatform == TargetPlatform.windows) {
          final deviceInfo = DeviceInfoPlugin();
          final windowsInfo = await deviceInfo.windowsInfo;
          return windowsInfo.deviceId;
        } else {
          return _loadOrCreateInstallId();
        }
      },
      operationName: 'ApiClient.getDeviceId',
      defaultValue: const Uuid().v4(),
    );

    return _deviceId!;
  }

  Future<String> _loadOrCreateInstallId() async {
    const key = 'api_installation_id_v1';
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(key);
    if (existing != null && existing.isNotEmpty) return existing;
    final generated = const Uuid().v4();
    await prefs.setString(key, generated);
    return generated;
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
                final json = _decodeJsonObjectResponse(response, endpoint);
                return UploadResponse.fromJson(json);
              } else {
                await _handleAuthExpiredIfNeeded(response, endpoint);
                final message = _extractErrorMessage(response, endpoint);
                throw Exception(message);
              }
            } on AuthExpiredException {
              return UploadResponse(
                success: false,
                message: authExpiredMessage,
              );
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
    String? lastRecordUid,
    int page = 0,
    int pageSize = 100,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    return await ErrorHandler.safeExecute(
          operation: () async {
            final url = Uri.parse('${AppConfig.instance.urlServer}$endpoint');
            final devId = await deviceId;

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
                      'LastRecordUId': lastRecordUid,
                      'Page': page,
                      'PageSize': pageSize,
                      'userCode': _userProvider.userCode,
                      'DeviceId': devId,
                    }),
                  )
                  .timeout(timeout);

              if (response.statusCode == 200) {
                //debugPrint(utf8.decode(response.bodyBytes));
                final json = _decodeJsonObjectResponse(response, endpoint);
                return PagedResponse<T>.fromJson(json, fromJson);
              } else {
                await _handleAuthExpiredIfNeeded(response, endpoint);
                final message = _extractErrorMessage(response, endpoint);
                throw Exception(message);
              }
            } on AuthExpiredException {
              return PagedResponse<T>(
                success: false,
                message: authExpiredMessage,
              );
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
      String? lastRecordUid,
      required String strEndPoint,
      required T Function(Map<String, dynamic>) fromJson}) {
    return downloadRecords<T>(
        endpoint: '/api/dataSync/$strEndPoint/download',
        fromJson: fromJson,
        lastSyncTime: lastSyncTime,
        lastRecordUid: lastRecordUid);
  }

  Future<List<Map<String, dynamic>>> fetchServerReportCacheManifest() async {
    final json = await _postReportCacheJson(
      '/api/dataSync/reportCache/manifest',
      const {},
    );
    return ((json['Data'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> downloadServerReportCacheItems(
    List<Map<String, String>> items,
  ) async {
    final json = await _postReportCacheJson(
      '/api/dataSync/reportCache/download',
      {'Items': items},
      timeout: const Duration(seconds: 120),
    );
    return ((json['Data'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> deleteServerReportCacheItems(
    List<Map<String, String>> items,
  ) async {
    for (var offset = 0; offset < items.length; offset += 50) {
      final end = offset + 50 < items.length ? offset + 50 : items.length;
      await _postReportCacheJson(
        '/api/dataSync/reportCache/delete',
        {'Items': items.sublist(offset, end)},
      );
    }
  }

  Future<Map<String, dynamic>> _postReportCacheJson(
    String endpoint,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final response = await http
        .post(
          Uri.parse('${AppConfig.instance.urlServer}$endpoint'),
          headers: {
            'Content-Type': 'application/json; charset=UTF-8',
            'Authorization': 'Bearer ${_userProvider.token}',
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);
    if (response.statusCode != 200) {
      await _handleAuthExpiredIfNeeded(response, endpoint);
      throw Exception(_extractErrorMessage(response, endpoint));
    }
    final json = _decodeJsonObjectResponse(response, endpoint);
    if (json['Success'] != true) {
      throw Exception(
          json['Message']?.toString() ?? 'Server report sync failed');
    }
    return json;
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
        final json =
            _decodeJsonObjectResponse(response, '/api/dataSync/getDeletedIds');
        final data =
            (_value(json, 'data', 'Data') as Map?)?.cast<String, dynamic>();
        final uidsList = _value(data ?? const {}, 'uids', 'Uids') as List?;

        return PagedResponse<String>(
          success: _boolValue(json, 'success', 'Success'),
          message: _stringValue(json, 'message', 'Message'),
          records: uidsList?.map((e) => e.toString()).toList() ?? [],
          totalCount: _intValue(data ?? const {}, 'totalCount', 'TotalCount'),
          page: _intValue(data ?? const {}, 'page', 'Page'),
          pageSize: _intValue(data ?? const {}, 'pageSize', 'PageSize',
              fallback: 100),
          hasMore: _boolValue(data ?? const {}, 'hasMore', 'HasMore'),
        );
      } else {
        await _handleAuthExpiredIfNeeded(
            response, '/api/dataSync/getDeletedIds');
        throw Exception(
            _extractErrorMessage(response, '/api/dataSync/getDeletedIds'));
      }
    } on AuthExpiredException {
      return PagedResponse<String>(
        success: false,
        message: authExpiredMessage,
      );
    } catch (e, stackTrace) {
      Log.e('下载删除记录失败', error: e, stackTrace: stackTrace);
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
        final json = _decodeJsonObjectResponse(
            response, '/api/dataSync/notifyDeletions');
        return ApiResponse<void>.fromJson(json, null);
      } else {
        await _handleAuthExpiredIfNeeded(
            response, '/api/dataSync/notifyDeletions');
        throw Exception(
            _extractErrorMessage(response, '/api/dataSync/notifyDeletions'));
      }
    } on AuthExpiredException {
      return ApiResponse<void>(
        success: false,
        message: authExpiredMessage,
      );
    } catch (e, stackTrace) {
      Log.e('通知删除失败', error: e, stackTrace: stackTrace);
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

  Map<String, dynamic> _decodeJsonObjectResponse(
    http.Response response,
    String endpoint,
  ) {
    final text = utf8.decode(response.bodyBytes);
    final contentType = response.headers['content-type'] ?? '';
    final trimmed = text.trimLeft();
    final looksJson = trimmed.startsWith('{') || trimmed.startsWith('[');

    if (!contentType.toLowerCase().contains('json') && !looksJson) {
      final summary = _summarizeBody(text);
      Log.e(
        'API响应不是JSON: endpoint=$endpoint, status=${response.statusCode}, '
        'contentType=$contentType, body=$summary',
      );
      throw FormatException(
        '服务器返回了非JSON响应: HTTP ${response.statusCode}, $contentType',
      );
    }

    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.cast<String, dynamic>();
      }
      Log.e(
        'API响应JSON根节点不是对象: endpoint=$endpoint, '
        'type=${decoded.runtimeType}, body=${_summarizeBody(text)}',
      );
      throw const FormatException('服务器返回JSON格式不符合预期');
    } on FormatException catch (e, stackTrace) {
      Log.e(
        'API响应JSON解析失败: endpoint=$endpoint, status=${response.statusCode}, '
        'contentType=$contentType, body=${_summarizeBody(text)}',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  String _extractErrorMessage(http.Response response, String endpoint) {
    if (isAuthExpiredResponse(
      response.statusCode,
      message: _tryExtractErrorMessage(response, endpoint),
    )) {
      return authExpiredMessage;
    }

    try {
      final json = _decodeJsonObjectResponse(response, endpoint);
      final message = _stringValue(json, 'Message', 'message');
      if (message.isNotEmpty) {
        Log.e(
          'API请求失败: endpoint=$endpoint, status=${response.statusCode}, '
          'message=$message',
        );
        return message;
      }
    } catch (_) {
      // The decode helper already logs the response summary.
    }

    final contentType = response.headers['content-type'] ?? '';
    final summary = _summarizeBody(utf8.decode(response.bodyBytes));
    Log.e(
      'API请求失败: endpoint=$endpoint, status=${response.statusCode}, '
      'contentType=$contentType, body=$summary',
    );
    return '请求失败: HTTP ${response.statusCode}';
  }

  Future<void> _handleAuthExpiredIfNeeded(
    http.Response response,
    String endpoint,
  ) async {
    final message = _tryExtractErrorMessage(response, endpoint);
    if (!isAuthExpiredResponse(response.statusCode, message: message)) {
      return;
    }

    await _userProvider.handleAuthExpired();
    throw const AuthExpiredException();
  }

  String? _tryExtractErrorMessage(http.Response response, String endpoint) {
    try {
      final json = _decodeJsonObjectResponse(response, endpoint);
      final message = _value(json, 'message', 'Message');
      if (message != null && message.toString().isNotEmpty) {
        return message.toString();
      }
    } catch (_) {
      // Decode helper already logs malformed responses where useful.
    }
    return null;
  }

  String _summarizeBody(String text, {int maxLength = 300}) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= maxLength) return normalized;
    return '${normalized.substring(0, maxLength)}...';
  }

  dynamic _value(Map<String, dynamic> json, String lower, String upper) =>
      json[lower] ?? json[upper];

  bool _boolValue(Map<String, dynamic> json, String lower, String upper) =>
      _value(json, lower, upper) as bool? ?? false;

  int _intValue(
    Map<String, dynamic> json,
    String lower,
    String upper, {
    int fallback = 0,
  }) =>
      _value(json, lower, upper) as int? ?? fallback;

  String _stringValue(Map<String, dynamic> json, String lower, String upper) =>
      _value(json, lower, upper)?.toString() ?? '';
}
