import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import '../../core/utils/log.dart';
import '../../config/app_config.dart';
import '../../config/user_provider.dart';
import 'auth_expiration.dart';

class DeviceRegistryApi {
  final UserProvider _userProvider;
  DeviceRegistryApi(this._userProvider);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=UTF-8',
        'Authorization': 'Bearer ${_userProvider.token}',
      };

  Future<List<Map<String, dynamic>>> getMyDevices() async {
    final uri = Uri.parse(
        '${AppConfig.instance.urlServer}/api/deviceRegistry/myDevices');
    final response = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      await _handleAuthExpiredIfNeeded(response, 'getMyDevices');
      throw Exception(_extractErrorMessage(response, 'getMyDevices'));
    }
    final data = _decodeJsonObjectResponse(response, 'getMyDevices');
    if (data['Success'] != true) {
      throw Exception(data['Message'] ?? 'load devices failed');
    }
    final list = (data['Data'] as List?) ?? const [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<String> createManualDevice(String name,
      {String description = ''}) async {
    final uri = Uri.parse(
        '${AppConfig.instance.urlServer}/api/deviceRegistry/createManualDevice');
    final response = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({'Name': name, 'Description': description}),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      await _handleAuthExpiredIfNeeded(response, 'createManualDevice');
      throw Exception(_extractErrorMessage(response, 'createManualDevice'));
    }
    final data = _decodeJsonObjectResponse(response, 'createManualDevice');
    if (data['Success'] != true) {
      throw Exception(data['Message'] ?? 'create manual device failed');
    }
    return data['Message']?.toString() ?? 'ok';
  }

  Future<String> bindRelayDevice(String hardwareId,
      {String name = 'Relay Device'}) async {
    final uri = Uri.parse(
        '${AppConfig.instance.urlServer}/api/deviceRegistry/bindRelay');
    final response = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({'HardwareId': hardwareId, 'Name': name}),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      await _handleAuthExpiredIfNeeded(response, 'bindRelayDevice');
      throw Exception(_extractErrorMessage(response, 'bindRelayDevice'));
    }
    final data = _decodeJsonObjectResponse(response, 'bindRelayDevice');
    if (data['Success'] != true) {
      throw Exception(data['Message'] ?? 'bind relay failed');
    }
    return data['Message']?.toString() ?? 'ok';
  }

  Future<String> activateCode(String code) async {
    final uri = Uri.parse(
        '${AppConfig.instance.urlServer}/api/entitlement/activateCode');
    final response = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({'Code': code}),
        )
        .timeout(const Duration(seconds: 10));
    final data = _decodeJsonObjectResponse(response, 'activateCode');
    if (response.statusCode != 200 || data['Success'] != true) {
      final message = data['Message']?.toString();
      if (isAuthExpiredResponse(response.statusCode, message: message)) {
        await _userProvider.handleAuthExpired();
        throw const AuthExpiredException();
      }
      throw Exception(message ?? 'activate failed');
    }
    return data['Message']?.toString() ?? 'ok';
  }

  Map<String, dynamic> _decodeJsonObjectResponse(
    http.Response response,
    String operation,
  ) {
    final text = utf8.decode(response.bodyBytes);
    final contentType = response.headers['content-type'] ?? '';
    final trimmed = text.trimLeft();
    final looksJson = trimmed.startsWith('{') || trimmed.startsWith('[');

    if (!contentType.toLowerCase().contains('json') && !looksJson) {
      Log.e(
        '[DeviceRegistryApi] 非JSON响应: operation=$operation, '
        'status=${response.statusCode}, contentType=$contentType, '
        'body=${_summarizeBody(text)}',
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
      throw const FormatException('服务器返回JSON格式不符合预期');
    } on FormatException catch (e, stackTrace) {
      Log.e(
        '[DeviceRegistryApi] JSON解析失败: operation=$operation, '
        'status=${response.statusCode}, body=${_summarizeBody(text)}',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  String _extractErrorMessage(http.Response response, String operation) {
    final errorMessage = _tryExtractErrorMessage(response, operation);
    if (isAuthExpiredResponse(response.statusCode, message: errorMessage)) {
      return authExpiredMessage;
    }
    if (errorMessage != null && errorMessage.isNotEmpty) {
      return errorMessage;
    }

    return '$operation failed: HTTP ${response.statusCode}';
  }

  Future<void> _handleAuthExpiredIfNeeded(
    http.Response response,
    String operation,
  ) async {
    final message = _tryExtractErrorMessage(response, operation);
    if (!isAuthExpiredResponse(response.statusCode, message: message)) return;

    await _userProvider.handleAuthExpired();
    throw const AuthExpiredException();
  }

  String? _tryExtractErrorMessage(http.Response response, String operation) {
    try {
      final data = _decodeJsonObjectResponse(response, operation);
      final message = data['Message'] ?? data['message'];
      if (message != null && message.toString().isNotEmpty) {
        return message.toString();
      }
    } catch (_) {
      // Decode helper already logged the response.
    }
    return null;
  }

  String _summarizeBody(String text, {int maxLength = 300}) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= maxLength) return normalized;
    return '${normalized.substring(0, maxLength)}...';
  }
}
