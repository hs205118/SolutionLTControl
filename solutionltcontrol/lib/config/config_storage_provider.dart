// config_storage.dart - 重构版本
import 'dart:convert';
import '../core/utils/log.dart';
import '../data/repositories/alarm_config.dart';
import '../data/repositories/ignore_config.dart';
import 'user_aware_provider.dart';

class ConfigStorageProvider extends UserAwareProvider {
  static const String _alarmConfigKey = 'alarm_configs4';
  static const String _ignoreConfigKey = 'ignore_configs4';

  List<AlarmConfig> _listAlarmConfig = [];
  List<IgnoreConfig> _listIgnoreConfig = [];

  List<AlarmConfig> get listAlarmConfig => _listAlarmConfig;
  List<IgnoreConfig> get listIgnoreConfig => _listIgnoreConfig;

  Future<void> initialize() async {
    try {
      await initializeUser();
      await loadAlarmConfigs();
      await loadIgnoreConfigs();
    } catch (e, st) {
      Log.e(
        'ConfigStorageProvider.initialize: 初始化失败',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  @override
  Future<void> onUserChanged() async {
    // 用户切换时重新加载配置
    await loadAlarmConfigs();
    await loadIgnoreConfigs();
  }

  // 保存预警配置（自动区分用户）
  Future<void> saveAlarmConfigs(List<AlarmConfig> configs) async {
    _listAlarmConfig = configs;
    final jsonList = configs.map((config) => config.toJson()).toList();
    await saveValue<String>(_alarmConfigKey, json.encode(jsonList));
    notifyListeners();
  }

  // 加载预警配置（自动区分用户）
  Future<bool> loadAlarmConfigs() async {
    final jsonString = await getValue<String>(_alarmConfigKey);
    if (jsonString == null) {
      _listAlarmConfig = [];
      return false;
    }

    try {
      final jsonList = json.decode(jsonString) as List;
      _listAlarmConfig = jsonList
          .map((json) => AlarmConfig.fromJson(json))
          .toList();
      return true;
    } catch (e) {
      Log.e('加载预警配置失败', error: e);
      _listAlarmConfig = [];
      return false;
    }
  }

  // 保存忽略配置（自动区分用户）
  Future<void> saveIgnoreConfigs(List<IgnoreConfig> configs) async {
    _listIgnoreConfig = configs;
    final jsonList = configs.map((config) => config.toJson()).toList();
    await saveValue(_ignoreConfigKey, json.encode(jsonList));
    notifyListeners();
  }

  // 加载忽略配置（自动区分用户）
  Future<bool> loadIgnoreConfigs() async {
    final jsonString = await getValue<String>(_ignoreConfigKey);
    if (jsonString == null) {
      _listIgnoreConfig = [];
      return false;
    }

    try {
      final jsonList = json.decode(jsonString) as List;
      _listIgnoreConfig = jsonList
          .map((json) => IgnoreConfig.fromJson(json))
          .toList();
      return true;
    } catch (e) {
      Log.e('加载忽略配置失败', error: e);
      _listIgnoreConfig = [];
      return false;
    }
  }

  AlarmConfig? getAlarmConfig(int nDeviceCode) {
    for (final cfg in _listAlarmConfig) {
      if (cfg.deviceCode == nDeviceCode) return cfg;
    }
    return null;
  }
}
