import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';
import '../../config/user_provider.dart';

class DeviceRegistryApi {
  final UserProvider _userProvider;
  DeviceRegistryApi(this._userProvider);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=UTF-8',
        'Authorization': 'Bearer ${_userProvider.token}',
      };

  Future<List<Map<String, dynamic>>> getMyDevices() async {
    final uri = Uri.parse('${AppConfig.instance.urlServer}/api/deviceRegistry/myDevices');
    final response = await http.get(uri, headers: _headers);
    if (response.statusCode != 200) {
      throw Exception('load devices failed: ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data['Success'] != true) {
      throw Exception(data['Message'] ?? 'load devices failed');
    }
    final list = (data['Data'] as List?) ?? const [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> createManualDevice(String name, {String description = ''}) async {
    final uri =
        Uri.parse('${AppConfig.instance.urlServer}/api/deviceRegistry/createManualDevice');
    final response = await http.post(
      uri,
      headers: _headers,
      body: jsonEncode({'Name': name, 'Description': description}),
    );
    if (response.statusCode != 200) {
      throw Exception('create manual device failed: ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data['Success'] != true) {
      throw Exception(data['Message'] ?? 'create manual device failed');
    }
  }

  Future<void> bindRelayDevice(String hardwareId, {String name = 'Relay Device'}) async {
    final uri = Uri.parse('${AppConfig.instance.urlServer}/api/deviceRegistry/bindRelay');
    final response = await http.post(
      uri,
      headers: _headers,
      body: jsonEncode({'HardwareId': hardwareId, 'Name': name}),
    );
    if (response.statusCode != 200) {
      throw Exception('bind relay failed: ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data['Success'] != true) {
      throw Exception(data['Message'] ?? 'bind relay failed');
    }
  }

  Future<String> activateCode(String code) async {
    final uri = Uri.parse('${AppConfig.instance.urlServer}/api/entitlement/activateCode');
    final response = await http.post(
      uri,
      headers: _headers,
      body: jsonEncode({'Code': code}),
    );
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200 || data['Success'] != true) {
      throw Exception(data['Message'] ?? 'activate failed');
    }
    return data['Message']?.toString() ?? 'ok';
  }

  Future<String> createOrder({
    required String channel,
    required int amountCent,
    String subject = 'MeterHelper service',
  }) async {
    final uri = Uri.parse('${AppConfig.instance.urlServer}/api/billing/createOrder');
    final response = await http.post(
      uri,
      headers: _headers,
      body: jsonEncode({
        'Channel': channel,
        'AmountCent': amountCent,
        'Subject': subject,
      }),
    );
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200 || data['Success'] != true) {
      throw Exception(data['Message'] ?? 'create order failed');
    }
    return data['Data']?['OrderNo']?.toString() ?? '';
  }
}
