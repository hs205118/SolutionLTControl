// config_storage.dart - 配置存储管理
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/utils/log.dart';
import '../data/repositories/alarm_config.dart';
import '../data/repositories/ignore_config.dart';

class ConfigStorageProvider extends ChangeNotifier {
  static const String _alarmConfigKey = 'alarm_configs4';
  static const String _ignoreConfigKey = 'ignore_configs4';

  List<AlarmConfig> _listAlarmConfig = [];
  List<IgnoreConfig> _listIgnoreConfig = [];

  List<AlarmConfig> get listAlarmConfig => _listAlarmConfig;
  List<IgnoreConfig> get listIgnoreConfig => _listIgnoreConfig;

  ConfigStorageProvider() {}

  Future<void> initialize() async {
    try {
      await loadAlarmConfigs();
      await loadIgnoreConfigs();
    } catch (e, st) {
      Log.e('DownloadBaseProvider.initialize: 初始化失败', error: e, stackTrace: st);
      rethrow;
    }
  }

  // 保存预警配置
  Future<void> saveAlarmConfigs(List<AlarmConfig> configs) async {
    _listAlarmConfig = configs;
    final prefs = await SharedPreferences.getInstance();
    final jsonList = configs.map((config) => config.toJson()).toList();
    await prefs.setString(_alarmConfigKey, json.encode(jsonList));
  }

  // 加载预警配置
  Future<bool> loadAlarmConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_alarmConfigKey);
    if (jsonString == null) return false;
    //print(jsonString + "::::");
    final jsonList = json.decode(jsonString) as List;
    _listAlarmConfig = jsonList
        .map((json) => AlarmConfig.fromJson(json))
        .toList();
    return true;
  }

  // 保存忽略配置
  Future<void> saveIgnoreConfigs(List<IgnoreConfig> configs) async {
    _listIgnoreConfig = configs;
    final prefs = await SharedPreferences.getInstance();
    final jsonList = configs.map((config) => config.toJson()).toList();
    await prefs.setString(_ignoreConfigKey, json.encode(jsonList));
  }

  // 加载忽略配置
  Future<bool> loadIgnoreConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_ignoreConfigKey);
    if (jsonString == null) return false;

    final jsonList = json.decode(jsonString) as List;
    _listIgnoreConfig = jsonList
        .map((json) => IgnoreConfig.fromJson(json))
        .toList();
    return true;
  }
}
