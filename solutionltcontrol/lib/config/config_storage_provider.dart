// config_storage.dart - 重构版本
import 'dart:convert';
import 'package:get_it/get_it.dart';
import '../core/utils/log.dart';
import '../data/repositories/alarm_config.dart';
import '../data/repositories/ignore_config.dart';
import '../services/communication/parsers/protocol_parser.dart';
import '../services/database/app_database.dart';
import 'download_config_provider.dart';
import 'user_aware_provider.dart';

class ObservedDeviceConfig {
  final int deviceCode;
  final String deviceName;
  final int? unitCode;
  final String? unitName;
  final String source;
  final DateTime updateTime;

  const ObservedDeviceConfig({
    required this.deviceCode,
    required this.deviceName,
    required this.source,
    required this.updateTime,
    this.unitCode,
    this.unitName,
  });

  factory ObservedDeviceConfig.fromJson(Map<String, dynamic> json) {
    return ObservedDeviceConfig(
      deviceCode: _safeInt(json['deviceCode']),
      deviceName: json['deviceName']?.toString() ?? '',
      unitCode: json['unitCode'] == null ? null : _safeInt(json['unitCode']),
      unitName: json['unitName']?.toString(),
      source: json['source']?.toString() ?? '',
      updateTime: DateTime.tryParse(json['updateTime']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceCode': deviceCode,
        'deviceName': deviceName,
        'unitCode': unitCode,
        'unitName': unitName,
        'source': source,
        'updateTime': updateTime.toIso8601String(),
      };

  static int _safeInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? -1;
  }
}

class ConfigStorageProvider extends UserAwareProvider {
  static const String _alarmConfigKey = 'alarm_configs4';
  static const String _ignoreConfigKey = 'ignore_configs4';
  static const String _alarmSettingsShowAllKey = 'alarm_settings_show_all';
  static const String _ignoreSettingsShowAllKey = 'ignore_settings_show_all';
  static const String _observedDeviceConfigKey = 'observed_device_configs';

  List<AlarmConfig> _listAlarmConfig = [];
  List<IgnoreConfig> _listIgnoreConfig = [];
  final Map<int, ObservedDeviceConfig> _observedDeviceConfigs = {};
  bool _alarmSettingsShowAll = false;
  bool _ignoreSettingsShowAll = false;

  List<AlarmConfig> get listAlarmConfig => _listAlarmConfig;
  List<IgnoreConfig> get listIgnoreConfig => _listIgnoreConfig;
  List<ObservedDeviceConfig> get observedDeviceConfigs =>
      _observedDeviceConfigs.values.toList(growable: false);
  Set<int> get observedDeviceCodes => _observedDeviceConfigs.keys.toSet();
  bool get alarmSettingsShowAll => _alarmSettingsShowAll;
  bool get ignoreSettingsShowAll => _ignoreSettingsShowAll;

  Future<void> initialize() async {
    try {
      await initializeUser();
      await loadAlarmConfigs();
      await loadIgnoreConfigs();
      await loadObservedDeviceConfigs();
      await loadSettingsDisplayOptions();
    } catch (e, st) {
      Log.e(
        'ConfigStorageProvider.initialize: initialize failed',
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
    await loadObservedDeviceConfigs();
    await loadSettingsDisplayOptions();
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
      _listAlarmConfig =
          jsonList.map((json) => AlarmConfig.fromJson(json)).toList();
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
      _listIgnoreConfig =
          jsonList.map((json) => IgnoreConfig.fromJson(json)).toList();
      return true;
    } catch (e) {
      Log.e('加载忽略配置失败', error: e);
      _listIgnoreConfig = [];
      return false;
    }
  }

  // 保存配置设置页的预警设置“全量显示”状态（自动区分用户）
  Future<void> saveAlarmSettingsShowAll(bool value) async {
    _alarmSettingsShowAll = value;
    await saveValue<bool>(_alarmSettingsShowAllKey, value);
    notifyListeners();
  }

  // 保存配置设置页的忽略设置“全量显示”状态（自动区分用户）
  Future<void> saveIgnoreSettingsShowAll(bool value) async {
    _ignoreSettingsShowAll = value;
    await saveValue<bool>(_ignoreSettingsShowAllKey, value);
    notifyListeners();
  }

  // 加载配置设置页显示偏好（自动区分用户）
  Future<void> loadSettingsDisplayOptions() async {
    _alarmSettingsShowAll =
        await getValueOrDefault<bool>(_alarmSettingsShowAllKey, false);
    _ignoreSettingsShowAll =
        await getValueOrDefault<bool>(_ignoreSettingsShowAllKey, false);
  }

  Future<void> recordObservedDevice({
    required int deviceCode,
    required String deviceName,
    required String source,
    int? unitCode,
    String? unitName,
  }) async {
    if (deviceCode < 0) return;
    final trimmedName = deviceName.trim();
    final trimmedUnitName = unitName?.trim();
    final existing = _observedDeviceConfigs[deviceCode];
    if (trimmedName.isEmpty && existing == null) return;

    final nextName = trimmedName.isNotEmpty
        ? trimmedName
        : existing?.deviceName ?? deviceCode.toString();
    final nextSource = source.trim().isNotEmpty ? source.trim() : 'unknown';
    final nextUnitName =
        trimmedUnitName?.isNotEmpty == true ? trimmedUnitName : null;

    if (existing != null &&
        existing.deviceName == nextName &&
        existing.source == nextSource &&
        existing.unitCode == unitCode &&
        existing.unitName == nextUnitName) {
      return;
    }

    _observedDeviceConfigs[deviceCode] = ObservedDeviceConfig(
      deviceCode: deviceCode,
      deviceName: nextName,
      unitCode: unitCode,
      unitName: nextUnitName,
      source: nextSource,
      updateTime: DateTime.now(),
    );
    await _saveObservedDeviceConfigs();
    notifyListeners();
  }

  Future<bool> loadObservedDeviceConfigs() async {
    final jsonString = await getValue<String>(_observedDeviceConfigKey);
    _observedDeviceConfigs.clear();
    if (jsonString == null || jsonString.isEmpty) {
      return false;
    }

    try {
      final jsonList = json.decode(jsonString) as List;
      for (final item in jsonList) {
        if (item is! Map) continue;
        final config = ObservedDeviceConfig.fromJson(
          item.cast<String, dynamic>(),
        );
        if (config.deviceCode >= 0 && config.deviceName.trim().isNotEmpty) {
          _observedDeviceConfigs[config.deviceCode] = config;
        }
      }
      return true;
    } catch (e) {
      Log.e('加载已观测设备配置失败', error: e);
      _observedDeviceConfigs.clear();
      return false;
    }
  }

  Future<void> _saveObservedDeviceConfigs() async {
    final jsonList =
        _observedDeviceConfigs.values.map((config) => config.toJson()).toList();
    await saveValue<String>(_observedDeviceConfigKey, json.encode(jsonList));
  }

  Future<void> hydrateObservedDevicesFromLocalHistory(
    DownloadConfigProvider configProvider,
  ) async {
    try {
      if (!GetIt.I.isRegistered<AppDatabase>()) return;
      final database = GetIt.I<AppDatabase>();
      await _hydrateObservedDevicesFromMonitorBoardHistory(
        database,
        configProvider,
      );
      await _hydrateObservedDevicesFromRawCollectionHistory(
        database,
        configProvider,
      );
    } catch (e, st) {
      Log.e(
        '从本地连接历史回填已观测设备失败',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> _hydrateObservedDevicesFromMonitorBoardHistory(
    AppDatabase database,
    DownloadConfigProvider configProvider,
  ) async {
    final configs = await database.getMonitorBoardLocalRelayConfigs();
    for (final config in configs) {
      final configId = config['id']?.toString() ?? '';
      if (configId.isEmpty) continue;
      final rows = await database.getMonitorBoardLocalRelayPackets(
        configId,
        limit: 500,
      );
      for (final row in rows) {
        final deviceCode = ObservedDeviceConfig._safeInt(row['deviceCode']);
        if (deviceCode < 0) continue;
        final unitCode = ObservedDeviceConfig._safeInt(row['unitCode']);
        final configName = config['name']?.toString() ?? '';
        await recordObservedDevice(
          deviceCode: deviceCode,
          deviceName: configProvider.getDeviceName(deviceCode, configName),
          unitCode: unitCode,
          unitName: configProvider.getUniteName(
            deviceCode,
            unitCode,
            unitCode == 0 ? '' : 'U$unitCode',
          ),
          source: 'monitorBoardLocalHistory',
        );
        break;
      }
    }
  }

  Future<void> _hydrateObservedDevicesFromRawCollectionHistory(
    AppDatabase database,
    DownloadConfigProvider configProvider,
  ) async {
    final parser = SimpleProtocolParser();
    final records = await database.getRawDataCollectionRecords();
    final observedCodes = <int>{};
    for (final record in records) {
      final recordId = record.uid;
      if (recordId.isEmpty) continue;
      final packets = await database.getRawDataCollectionPacketsById(recordId);
      for (final packet in packets) {
        final rawData = packet.rawData;
        if (rawData == null || rawData.isEmpty) continue;
        final parsedPackets = parser.parseBytes(
          rawData.toList(),
          connectionId: recordId,
          deviceId: recordId,
        );
        for (final parsed in parsedPackets) {
          if (parsed.mtypeCode < 0 || !observedCodes.add(parsed.mtypeCode)) {
            continue;
          }
          await recordObservedDevice(
            deviceCode: parsed.mtypeCode,
            deviceName: configProvider.getDeviceName(
              parsed.mtypeCode,
              parsed.deviceName.trim().isNotEmpty
                  ? parsed.deviceName
                  : record.showName ?? '',
            ),
            unitCode: parsed.dtypeCode,
            unitName: configProvider.getUniteName(
              parsed.mtypeCode,
              parsed.dtypeCode,
              parsed.dtypeCode == 0 ? '' : 'U${parsed.dtypeCode}',
            ),
            source: 'rawCollectionHistory',
          );
        }
      }
    }
  }

  AlarmConfig? getAlarmConfig(int nDeviceCode) {
    for (final cfg in _listAlarmConfig) {
      if (cfg.deviceCode == nDeviceCode) return cfg;
    }
    return null;
  }
}
