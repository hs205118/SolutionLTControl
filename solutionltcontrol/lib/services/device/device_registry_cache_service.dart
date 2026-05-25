import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/services/api/device_registry_api.dart';

class DeviceRegistryCacheService {
  static const _cacheKey = 'device_registry_cache_v1';
  final DeviceRegistryApi _api;

  DeviceRegistryCacheService(this._api);

  Future<List<Map<String, dynamic>>> refreshFromServer() async {
    final devices = await _api.getMyDevices();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey, jsonEncode(devices));
    return devices;
  }

  Future<List<Map<String, dynamic>>> loadCached() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_cacheKey);
    if (text == null || text.isEmpty) {
      return const [];
    }
    final data = jsonDecode(text);
    if (data is List) {
      return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }
}
