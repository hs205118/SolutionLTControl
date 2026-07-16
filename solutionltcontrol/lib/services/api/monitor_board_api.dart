import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/services/api/auth_expiration.dart';

class MonitorBoardApi {
  static const Duration _defaultTimeout = Duration(seconds: 10);
  static const String _timeoutMessage = '请求超时，请检查服务器地址或网络连接';
  static const String _networkMessage = '网络连接失败，请检查服务器地址或网络连接';

  final UserProvider userProvider;

  MonitorBoardApi(this.userProvider);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=UTF-8',
        if (userProvider.token?.isNotEmpty == true)
          'Authorization': 'Bearer ${userProvider.token}',
      };

  Uri _uri(String path, [Map<String, String?> query = const {}]) {
    final base = AppConfig.instance.urlServer.replaceFirst(RegExp(r'/$'), '');
    final filtered = <String, String>{};
    query.forEach((key, value) {
      if (value != null && value.isNotEmpty) filtered[key] = value;
    });
    return Uri.parse('$base$path')
        .replace(queryParameters: filtered.isEmpty ? null : filtered);
  }

  Future<Map<String, dynamic>> snapshot() async {
    return _getJson('/api/monitorBoard/snapshot');
  }

  Future<Map<String, dynamic>> history(
    int deviceId, {
    int page = 1,
    int perPage = 100,
    int? offset,
    int? limit,
    int? sessionId,
    String? start,
    String? end,
  }) async {
    return _getJson('/api/monitorBoard/history/$deviceId', {
      'page': '$page',
      'per_page': '$perPage',
      'offset': offset == null ? null : '$offset',
      'limit': limit == null ? null : '$limit',
      'SessionId': sessionId == null ? null : '$sessionId',
      'start': start,
      'end': end,
    });
  }

  Future<Map<String, dynamic>> activationRecords(
    int deviceId, {
    int page = 1,
    int perPage = 50,
  }) async {
    return _getJson('/api/monitorBoard/activationRecords/$deviceId', {
      'page': '$page',
      'per_page': '$perPage',
    });
  }

  Uri exportUri(int deviceId, {int? sessionId, String? start, String? end}) {
    return _uri('/api/monitorBoard/export/$deviceId', {
      'token': userProvider.token,
      'SessionId': sessionId == null ? null : '$sessionId',
      'start': start,
      'end': end,
    });
  }

  Future<Uint8List> exportBytes(
    int deviceId, {
    int? sessionId,
    String? start,
    String? end,
  }) async {
    final uri =
        exportUri(deviceId, sessionId: sessionId, start: start, end: end);
    try {
      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final text = utf8.decode(response.bodyBytes, allowMalformed: true);
        if (isAuthExpiredResponse(response.statusCode, message: text)) {
          await userProvider.handleAuthExpired();
          throw const AuthExpiredException();
        }
        Log.e(
          'MonitorBoardApi export failed: GET $uri, HTTP ${response.statusCode}, body=${_bodySummary(text)}',
          error: Exception('HTTP ${response.statusCode}'),
        );
        throw Exception('HTTP ${response.statusCode}');
      }
      return response.bodyBytes;
    } catch (e, stackTrace) {
      Log.e('MonitorBoardApi export $uri failed',
          error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<String> activate(String businessDeviceId,
      {String cardCode = ''}) async {
    final data = await _postJson('/api/monitorBoard/activate', {
      'BusinessDeviceId': businessDeviceId,
      'CardCode': cardCode,
    });
    return _message(data);
  }

  Future<String> bindRelay(
      {required String hardwareId, required String name}) async {
    final data = await _postJson(
      '/api/monitorBoard/bindRelay',
      {'HardwareId': hardwareId, 'Name': name},
    );
    return _message(data);
  }

  Future<String> upsertLocalRelay(
      {required String hardwareId, required String name}) async {
    final data = await upsertLocalRelayInfo(hardwareId: hardwareId, name: name);
    return data['Message']?.toString() ?? 'OK';
  }

  Future<Map<String, dynamic>> upsertLocalRelayInfo(
      {required String hardwareId, required String name}) async {
    return await _postJson(
      '/api/monitorBoard/upsertLocalRelay',
      {'HardwareId': hardwareId, 'Name': name},
    );
  }

  Future<String> uploadLocalRelayData({
    required String hardwareId,
    required String name,
    required String reportId,
    required String reportName,
    required List<Map<String, String?>> packets,
    String status = 'saved',
  }) async {
    // 修改时间：2026-07-14  修改原因：说明手机/电脑本地 SQLite 到服务端接收接口的边界。
    // 本方法只负责把本地待同步行转换为 HTTP JSON；它不直接操作服务端 Redis、SQLite
    // 或 MySQL。Status 驱动服务端会话状态，BatchId 用于服务端 SQLite 幂等去重，
    // Packets 保留原始帧和客户端采集时间，服务端收到后仍会再次解析校验。
    final batchId =
        '$reportId-${DateTime.now().microsecondsSinceEpoch}-${packets.length}';
    final data = await _postJson('/api/monitorBoard/uploadLocalRelayData', {
      'HardwareId': hardwareId,
      'Name': name,
      'ReportId': reportId,
      'ReportName': reportName,
      'Status': status,
      'BatchId': batchId,
      'Packets': packets
          .map((packet) => {
                'PayloadHex': packet['PayloadHex'],
                'MeasuredAt': packet['MeasuredAt'],
              })
          .toList(),
    });
    return _message(data);
  }

  Future<Map<String, dynamic>> uploadMeasurementBatch(
    Map<String, dynamic> batch,
  ) {
    return _postJson('/api/v2/measurement/batches', batch);
  }

  Future<Map<String, dynamic>> syncMeasurements(
    Map<String, dynamic> cursors,
  ) {
    return _postJson('/api/v2/measurement/sync', cursors);
  }

  Future<Map<String, dynamic>> completeMeasurementV2(
    int sessionId, {
    String? reportName,
  }) {
    return _postJson('/api/v2/sessions/$sessionId/complete', {
      if (reportName?.isNotEmpty == true) 'report_name': reportName,
    });
  }

  Future<Map<String, dynamic>> reportManifest(int sessionId) {
    return _getJson('/api/v2/reports/$sessionId/manifest');
  }

  Future<http.StreamedResponse> openReportDownload({
    required int sessionId,
    required int version,
    int startByte = 0,
    String? etag,
  }) async {
    final uri = _uri('/api/v2/reports/$sessionId/versions/$version/download');
    final request = http.Request('GET', uri)
      ..headers.addAll(_headers)
      ..headers.remove('Content-Type');
    if (startByte > 0) {
      request.headers['Range'] = 'bytes=$startByte-';
      if (etag?.isNotEmpty == true) request.headers['If-Range'] = etag!;
    }
    final response =
        await http.Client().send(request).timeout(const Duration(seconds: 60));
    if (response.statusCode == 401 || response.statusCode == 403) {
      final body = await response.stream.bytesToString();
      if (isAuthExpiredResponse(response.statusCode, message: body)) {
        await userProvider.handleAuthExpired();
        throw const AuthExpiredException();
      }
      throw Exception('报告下载无权限 (HTTP ${response.statusCode})');
    }
    return response;
  }

  Future<Map<String, dynamic>?> activeMeasurement(int deviceId) async {
    final data =
        await _getJson('/api/monitorBoard/measurement/active/$deviceId');
    return (data['Data'] as Map?)?.cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> measurementDetail(int sessionId) async {
    return _getJson('/api/monitorBoard/measurement/detail/$sessionId');
  }

  Future<Map<String, dynamic>> startMeasurement(int deviceId) async {
    final data = await _postJson(
      '/api/monitorBoard/measurement/start',
      {'DeviceId': deviceId},
    );
    return (data['Data'] as Map).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> pauseMeasurement(int sessionId) async {
    final data = await _postJson(
      '/api/monitorBoard/measurement/pause',
      {'SessionId': sessionId},
    );
    return (data['Data'] as Map).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> resumeMeasurement(int sessionId) async {
    final data = await _postJson(
      '/api/monitorBoard/measurement/resume',
      {'SessionId': sessionId},
    );
    return (data['Data'] as Map).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> finishMeasurement(int sessionId) async {
    final data = await _postJson(
      '/api/monitorBoard/measurement/finish',
      {'SessionId': sessionId},
    );
    return (data['Data'] as Map).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> saveMeasurement(
    int sessionId,
    String reportName,
  ) async {
    final data = await _postJson(
      '/api/monitorBoard/measurement/save',
      {'SessionId': sessionId, 'ReportName': reportName},
    );
    return (data['Data'] as Map).cast<String, dynamic>();
  }

  Future<String> discardMeasurement(int sessionId) async {
    final data = await _postJson(
      '/api/monitorBoard/measurement/discard',
      {'SessionId': sessionId},
    );
    return _message(data);
  }

  Future<List<Map<String, dynamic>>> reports(
    int deviceId, {
    int? page,
    int? perPage,
    String? keyword,
    String? start,
    String? end,
  }) async {
    final data = await reportsPaged(
      deviceId,
      page: page ?? 1,
      perPage: perPage ?? 100,
      keyword: keyword,
      start: start,
      end: end,
    );
    final list = data['Data'] as List? ?? const [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> reportsPaged(
    int deviceId, {
    int page = 1,
    int perPage = 20,
    String? keyword,
    String? start,
    String? end,
  }) async {
    final data = await _getJson('/api/monitorBoard/reports/$deviceId', {
      'page': '$page',
      'per_page': '$perPage',
      'q': keyword,
      'start': start,
      'end': end,
    });
    final list = data['Data'] as List? ?? const [];
    return {
      ...data,
      'Data': list.cast<Map<String, dynamic>>(),
    };
  }

  Future<Map<String, dynamic>> reportDetail(int sessionId) async {
    return _getJson('/api/monitorBoard/report/$sessionId');
  }

  Future<Map<String, dynamic>> updateReport(
    int sessionId,
    String reportName,
  ) async {
    final data = await _postJson(
      '/api/monitorBoard/report/$sessionId',
      {'ReportName': reportName},
    );
    return (data['Data'] as Map).cast<String, dynamic>();
  }

  Future<String> deleteReport(int sessionId) async {
    final data = await _postJson('/api/monitorBoard/report/$sessionId/delete');
    return _message(data);
  }

  Future<String> unbind(int bindingId) async {
    final data = await _postJson('/api/monitorBoard/unbind/$bindingId');
    return _message(data);
  }

  Future<String> deleteLocalRelayConfig({
    String? businessDeviceId,
    String? hardwareId,
  }) async {
    final data = await _postJson(
      '/api/monitorBoard/deleteLocalRelayConfig',
      {
        if (businessDeviceId?.isNotEmpty == true)
          'BusinessDeviceId': businessDeviceId,
        if (hardwareId?.isNotEmpty == true) 'HardwareId': hardwareId,
      },
    );
    return _message(data);
  }

  Future<String> share(List<int> deviceIds, String toLogin) async {
    final normalizedLogin = toLogin.trim();
    if (normalizedLogin.isEmpty) {
      throw ArgumentError.value(toLogin, 'toLogin', '目标账户不能为空');
    }
    if (deviceIds.isEmpty) {
      throw ArgumentError.value(deviceIds, 'deviceIds', '请至少选择一个设备');
    }
    final data = await _postJson(
      '/api/monitorBoard/share',
      {'DeviceIds': deviceIds, 'ToLogin': normalizedLogin},
    );
    return _message(data);
  }

  Future<List<Map<String, dynamic>>> invitations() async {
    final data = await _getJson('/api/monitorBoard/invitations');
    final list = data['Data'] as List? ?? const [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<String> invitationAction(int inviteId, String action) async {
    final data =
        await _postJson('/api/monitorBoard/invitations/$inviteId/$action');
    return _message(data);
  }

  Future<Map<String, dynamic>> _getJson(
    String path, [
    Map<String, String?> query = const {},
  ]) async {
    final uri = _uri(path, query);
    try {
      final response =
          await http.get(uri, headers: _headers).timeout(_defaultTimeout);
      return _decode(response, method: 'GET', uri: uri);
    } on TimeoutException {
      Log.w('MonitorBoardApi GET $uri $_timeoutMessage');
      throw Exception(_timeoutMessage);
    } on http.ClientException catch (e, stackTrace) {
      Log.e('MonitorBoardApi GET $uri $_networkMessage',
          error: e, stackTrace: stackTrace);
      throw Exception(_networkMessage);
    } catch (e, stackTrace) {
      Log.e('MonitorBoardApi GET $uri failed',
          error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final uri = _uri(path);
    try {
      final response = await http
          .post(
            uri,
            headers: _headers,
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(_defaultTimeout);
      return _decode(response, method: 'POST', uri: uri);
    } on TimeoutException {
      Log.w('MonitorBoardApi POST $uri $_timeoutMessage');
      throw Exception(_timeoutMessage);
    } on http.ClientException catch (e, stackTrace) {
      Log.e('MonitorBoardApi POST $uri $_networkMessage',
          error: e, stackTrace: stackTrace);
      throw Exception(_networkMessage);
    } catch (e, stackTrace) {
      Log.e('MonitorBoardApi POST $uri failed',
          error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  Map<String, dynamic> _decode(
    http.Response response, {
    required String method,
    required Uri uri,
  }) {
    final contentType = response.headers['content-type'] ?? '';
    final text = response.bodyBytes.isEmpty
        ? ''
        : utf8.decode(response.bodyBytes, allowMalformed: true);

    if (isAuthExpiredResponse(response.statusCode, message: text)) {
      unawaited(userProvider.handleAuthExpired());
      throw const AuthExpiredException();
    }

    if (!_looksLikeJson(contentType, text)) {
      final message =
          '服务器返回非JSON响应: HTTP ${response.statusCode}, content-type=$contentType';
      Log.e(
        '$message, $method $uri, body=${_bodySummary(text)}',
        error: Exception(message),
      );
      throw Exception(message);
    }

    late final Map<String, dynamic> body;
    try {
      body = text.isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(text) as Map).cast<String, dynamic>();
    } on FormatException catch (e, stackTrace) {
      Log.e(
        'MonitorBoardApi JSON解析失败: $method $uri, HTTP ${response.statusCode}, body=${_bodySummary(text)}',
        error: e,
        stackTrace: stackTrace,
      );
      throw Exception('服务器响应解析失败: HTTP ${response.statusCode}');
    }

    final ok = body['Success'] == true || body['flag'] == true;
    if (response.statusCode < 200 || response.statusCode >= 300 || !ok) {
      final message =
          body['Message']?.toString() ?? body['msg']?.toString() ?? '请求失败';
      Log.e(
        'MonitorBoardApi请求失败: $method $uri, HTTP ${response.statusCode}, message=$message, body=${_bodySummary(text)}',
        error: Exception(message),
      );
      throw Exception('$message (HTTP ${response.statusCode})');
    }
    return body;
  }

  bool _looksLikeJson(String contentType, String text) {
    final type = contentType.toLowerCase();
    if (type.contains('application/json') || type.contains('+json')) {
      return true;
    }
    final trimmed = text.trimLeft();
    return trimmed.isEmpty ||
        trimmed.startsWith('{') ||
        trimmed.startsWith('[');
  }

  String _bodySummary(String body) {
    final normalized = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= 500) return normalized;
    return '${normalized.substring(0, 500)}...';
  }

  String _message(Map<String, dynamic> data) {
    return data['Message']?.toString() ?? data['msg']?.toString() ?? '操作成功';
  }
}
