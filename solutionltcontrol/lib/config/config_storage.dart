// config_storage.dart - 配置存储管理
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/repositories/alarm_config.dart';
import '../data/repositories/ignore_config.dart';

class ConfigStorage {
  static const String _alarmConfigKey = 'alarm_configs4';
  static const String _ignoreConfigKey = 'ignore_configs4';

  // 保存预警配置
  static Future<void> saveAlarmConfigs(List<AlarmConfig> configs) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = configs.map((config) => config.toJson()).toList();
    await prefs.setString(_alarmConfigKey, json.encode(jsonList));
  }

  // 加载预警配置
  static Future<List<AlarmConfig>> loadAlarmConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_alarmConfigKey);
    if (jsonString == null) return [];
    //print(jsonString + "::::");
    final jsonList = json.decode(jsonString) as List;
    return jsonList.map((json) => AlarmConfig.fromJson(json)).toList();
  }

  // 保存忽略配置
  static Future<void> saveIgnoreConfigs(List<IgnoreConfig> configs) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = configs.map((config) => config.toJson()).toList();
    await prefs.setString(_ignoreConfigKey, json.encode(jsonList));
  }

  // 加载忽略配置
  static Future<List<IgnoreConfig>> loadIgnoreConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_ignoreConfigKey);
    if (jsonString == null) return [];

    final jsonList = json.decode(jsonString) as List;
    return jsonList.map((json) => IgnoreConfig.fromJson(json)).toList();
  }
}
