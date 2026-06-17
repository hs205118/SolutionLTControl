import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/config/user_provider.dart';

class MonitorBoardApi {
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
    final response = await http
        .get(_uri('/api/monitorBoard/snapshot'), headers: _headers)
        .timeout(const Duration(seconds: 10));
    return _decode(response);
  }

  Future<Map<String, dynamic>> history(
    int deviceId, {
    int page = 1,
    int perPage = 100,
    String? start,
    String? end,
  }) async {
    final response = await http
        .get(
          _uri('/api/monitorBoard/history/$deviceId', {
            'page': '$page',
            'per_page': '$perPage',
            'start': start,
            'end': end,
          }),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 10));
    return _decode(response);
  }

  Future<Map<String, dynamic>> activationRecords(
    int deviceId, {
    int page = 1,
    int perPage = 50,
  }) async {
    final response = await http
        .get(
          _uri('/api/monitorBoard/activationRecords/$deviceId', {
            'page': '$page',
            'per_page': '$perPage',
          }),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 10));
    return _decode(response);
  }

  Uri exportUri(int deviceId, {String? start, String? end}) {
    return _uri('/api/monitorBoard/export/$deviceId', {
      'token': userProvider.token,
      'start': start,
      'end': end,
    });
  }

  Future<String> activate(String businessDeviceId,
      {String cardCode = ''}) async {
    final response = await http.post(
      _uri('/api/monitorBoard/activate'),
      headers: _headers,
      body: jsonEncode({
        'BusinessDeviceId': businessDeviceId,
        'CardCode': cardCode,
      }),
    );
    return _message(response);
  }

  Future<String> bindRelay(
      {required String hardwareId, required String name}) async {
    final response = await http.post(
      _uri('/api/monitorBoard/bindRelay'),
      headers: _headers,
      body: jsonEncode({'HardwareId': hardwareId, 'Name': name}),
    );
    return _message(response);
  }

  Future<String> upsertLocalRelay(
      {required String hardwareId, required String name}) async {
    final response = await http.post(
      _uri('/api/monitorBoard/upsertLocalRelay'),
      headers: _headers,
      body: jsonEncode({'HardwareId': hardwareId, 'Name': name}),
    );
    return _message(response);
  }

  Future<String> uploadLocalRelayData({
    required String hardwareId,
    required String name,
    required List<String> packets,
  }) async {
    final response = await http.post(
      _uri('/api/monitorBoard/uploadLocalRelayData'),
      headers: _headers,
      body: jsonEncode({
        'HardwareId': hardwareId,
        'Name': name,
        'Packets': packets.map((e) => {'PayloadHex': e}).toList(),
      }),
    );
    return _message(response);
  }

  Future<String> unbind(int bindingId) async {
    final response = await http.post(
      _uri('/api/monitorBoard/unbind/$bindingId'),
      headers: _headers,
    );
    return _message(response);
  }

  Future<String> share(List<int> deviceIds, String toLogin) async {
    final response = await http.post(
      _uri('/api/monitorBoard/share'),
      headers: _headers,
      body: jsonEncode({'DeviceIds': deviceIds, 'ToLogin': toLogin}),
    );
    return _message(response);
  }

  Future<List<Map<String, dynamic>>> invitations() async {
    final response = await http.get(
      _uri('/api/monitorBoard/invitations'),
      headers: _headers,
    );
    final data = _decode(response);
    final list = data['Data'] as List? ?? const [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<String> invitationAction(int inviteId, String action) async {
    final response = await http.post(
      _uri('/api/monitorBoard/invitations/$inviteId/$action'),
      headers: _headers,
    );
    return _message(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final body = response.bodyBytes.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final ok = body['Success'] == true || body['flag'] == true;
    if (response.statusCode < 200 || response.statusCode >= 300 || !ok) {
      throw Exception(
          body['Message'] ?? body['msg'] ?? '请求失败: ${response.statusCode}');
    }
    return body;
  }

  String _message(http.Response response) {
    final data = _decode(response);
    return data['Message']?.toString() ?? data['msg']?.toString() ?? '操作成功';
  }
}
