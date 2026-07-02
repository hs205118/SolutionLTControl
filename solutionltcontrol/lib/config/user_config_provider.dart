//有些配置绑定对应用户的继承自UserAwareProvider
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'user_aware_provider.dart';

class UserConfigProvider extends UserAwareProvider {
  ///是否允许启用巡检
  static const String _useLiteModeKey = 'use_lite_mode';

  ///是否允许启用巡检
  static const String _enableInspectionKey = 'enable_inspection';

  ///是否启用采集巡检大类
  static const String _enableCollectionInspectionGroupKey =
      'enable_collection_inspection_group';

  ///是否启用数据看板大类
  static const String _enableMonitorBoardGroupKey =
      'enable_monitor_board_group';

  ///是否启用数据采集小类
  static const String _enableDataCollectionKey = 'enable_data_collection';

  ///是否启用服务器设备监听小类
  static const String _enableServerMonitorDevicesKey =
      'enable_server_monitor_devices';

  ///是否启用本地设备监听小类
  static const String _enableLocalMonitorDevicesKey =
      'enable_local_monitor_devices';

  ///允许同时连接的设备数量
  static const String _deviceQuantityKey = 'device_quantity';

  ///是否启用同步数据到服务器
  static const String _syncDataKey = 'sync_data';

  ///选择的主题 黑色 和 亮色
  static const String _themeIndexKey = 'theme_index';

  //选择的程序的多语言
  static const String _languageCodeKey = 'language_code';
  //选择程序的配置（设备名字那些）对应的语言
  static const String _configLanguageCodeKey = 'config_language_code';

  ///是否启用模拟设备
  static const String _enableMockDeviceKey = 'enable_mock_device';

  ///是否启用BLE设备过滤（过滤掉无名设备）
  static const String _enableBleFilterKey = 'enable_ble_filter';

  //使用精简模式
  bool _useLiteMode = false;
  bool _enableInspection = true;
  bool _enableCollectionInspectionGroup = true;
  bool _enableMonitorBoardGroup = true;
  bool _enableDataCollection = true;
  bool _enableServerMonitorDevices = true;
  bool _enableLocalMonitorDevices = true;
  //默认一个
  int _deviceQuantity = 1;

  bool _syncData = false;

  int _themeIndex = 0;

  String _languageCode = '';

  String _configLanguageCode = '';

  bool _enableMockDevice = false;

  bool _enableBleFilter = true; // 默认启用过滤

  Future<void> initialize() async {
    await initializeUser();
    await initializeValue();
  }

  @override
  Future<void> onUserChanged() async {
    await initializeValue();
  }

  Future<void> initializeValue() async {
    //此处只是登录后的值，没登录直接返回的是false
    _enableInspection = await getValue<bool>(_enableInspectionKey) ?? true;
    _enableCollectionInspectionGroup =
        await getValue<bool>(_enableCollectionInspectionGroupKey) ?? true;
    _enableMonitorBoardGroup =
        await getValue<bool>(_enableMonitorBoardGroupKey) ?? true;
    _enableDataCollection =
        await getValue<bool>(_enableDataCollectionKey) ?? true;
    _enableServerMonitorDevices =
        await getValue<bool>(_enableServerMonitorDevicesKey) ?? true;
    _enableLocalMonitorDevices =
        await getValue<bool>(_enableLocalMonitorDevicesKey) ?? true;
    _useLiteMode = await getValue<bool>(_useLiteModeKey) ?? false;
    //没登录直接返回的是1
    _deviceQuantity = await getValue<int>(_deviceQuantityKey) ?? 1;

    _syncData = await getValue<bool>(_syncDataKey) ?? false;

    _themeIndex = await getValue<int>(_themeIndexKey) ?? 0;

    _languageCode = await getValue<String>(_languageCodeKey) ??
        _getDefaultLanguageByRegion();

    debugPrint('初始化语言: $_languageCode');

    _configLanguageCode = await getValue<String>(_configLanguageCodeKey) ??
        _getDefaultLanguageByRegion();

    _enableMockDevice = await getValue<bool>(_enableMockDeviceKey) ?? false;

    _enableBleFilter = await getValue<bool>(_enableBleFilterKey) ?? true;

    await _normalizeFeatureEnableSettings();
  }

  Future<void> _normalizeFeatureEnableSettings() async {
    bool changed = false;

    if (_useLiteMode && _enableCollectionInspectionGroup) {
      _enableCollectionInspectionGroup = false;
      changed = true;
      await saveValue<bool>(
        _enableCollectionInspectionGroupKey,
        _enableCollectionInspectionGroup,
      );
    }

    if (_enableCollectionInspectionGroup &&
        !_enableDataCollection &&
        !_enableInspection) {
      _enableDataCollection = true;
      changed = true;
      await saveValue<bool>(_enableDataCollectionKey, _enableDataCollection);
    }

    if (_enableMonitorBoardGroup &&
        !_enableServerMonitorDevices &&
        !_enableLocalMonitorDevices &&
        !_enableInspection &&
        !_useLiteMode) {
      _enableLocalMonitorDevices = true;
      changed = true;
      await saveValue<bool>(
        _enableLocalMonitorDevicesKey,
        _enableLocalMonitorDevices,
      );
    }

    if (!_enableCollectionInspectionGroup &&
        !_enableMonitorBoardGroup &&
        !_useLiteMode &&
        !_enableInspection) {
      _enableMonitorBoardGroup = true;
      _enableLocalMonitorDevices = true;
      changed = true;
      await saveValue<bool>(_enableMonitorBoardGroupKey, true);
      await saveValue<bool>(_enableLocalMonitorDevicesKey, true);
    }

    if (changed) {
      notifyListeners();
    }
  }

  Future<void> setEnableInspection(bool enableInspection) async {
    _enableInspection = enableInspection;
    await saveValue<bool>(_enableInspectionKey, _enableInspection);
    notifyListeners();
  }

  Future<void> setEnableCollectionInspectionGroup(bool enabled) async {
    _enableCollectionInspectionGroup = enabled;
    await saveValue<bool>(_enableCollectionInspectionGroupKey, enabled);
    if (enabled && _useLiteMode) {
      _useLiteMode = false;
      await saveValue<bool>(_useLiteModeKey, _useLiteMode);
    }
    notifyListeners();
  }

  Future<void> setEnableMonitorBoardGroup(bool enabled) async {
    _enableMonitorBoardGroup = enabled;
    await saveValue<bool>(_enableMonitorBoardGroupKey, enabled);
    notifyListeners();
  }

  Future<void> setEnableDataCollection(bool enabled) async {
    _enableDataCollection = enabled;
    await saveValue<bool>(_enableDataCollectionKey, enabled);
    notifyListeners();
  }

  Future<void> setEnableDataInspection(bool enabled) async {
    await setEnableInspection(enabled);
  }

  Future<void> setEnableServerMonitorDevices(bool enabled) async {
    _enableServerMonitorDevices = enabled;
    await saveValue<bool>(_enableServerMonitorDevicesKey, enabled);
    notifyListeners();
  }

  Future<void> setEnableLocalMonitorDevices(bool enabled) async {
    _enableLocalMonitorDevices = enabled;
    await saveValue<bool>(_enableLocalMonitorDevicesKey, enabled);
    notifyListeners();
  }

  Future<void> setUseLiteMode(bool useLiteMode) async {
    if (_useLiteMode == useLiteMode) {
      return;
    }
    _useLiteMode = useLiteMode;
    await saveValue<bool>(_useLiteModeKey, _useLiteMode);
    if (useLiteMode && _enableCollectionInspectionGroup) {
      _enableCollectionInspectionGroup = false;
      await saveValue<bool>(
        _enableCollectionInspectionGroupKey,
        _enableCollectionInspectionGroup,
      );
    }
    notifyListeners();
  }

  Future<void> setDeviceQuantity(int quantity) async {
    _deviceQuantity = quantity;
    await saveValue<int>(_deviceQuantityKey, _deviceQuantity);
    notifyListeners();
  }

  Future<void> setSyncData(bool syncData) async {
    _syncData = syncData;
    await saveValue<bool>(_syncDataKey, syncData);
    notifyListeners();
  }

  Future<void> setThemeIndex(int index) async {
    _themeIndex = index;
    await saveValue<int>(_themeIndexKey, _themeIndex);
    notifyListeners();
  }

  Future<void> setLanguageCode(String lang) async {
    _languageCode = lang;
    await saveValue<String>(_languageCodeKey, _languageCode);
    notifyListeners();
  }

  Future<void> setConfigLanguageCode(String configLangaugeCode) async {
    _configLanguageCode = configLangaugeCode;
    await saveValue<String>(_configLanguageCodeKey, _configLanguageCode);
    notifyListeners();
  }

  Future<bool> getEnableInspection() async {
    if (!getCanUseDataInspectionFeatures() || !isLogin()) {
      // Windows 或未登录时不允许巡检
      return false;
    }
    return _enableInspection;
  }

  bool getUseLiteMode() {
    return _useLiteMode;
  }

  Future<bool> getUseLiteModeSync() async {
    return _useLiteMode;
  }

  int getDeviceQuantity() {
    if (!isLogin()) {
      //只要没登录就默认1个
      return 1;
    }
    if (_deviceQuantity < 0) {
      return 9999;
    }
    return _deviceQuantity;
  }

  bool getShowInspectionFeatures() {
    return getShowDataInspectionFeatures();
  }

  bool getEnableCollectionInspectionGroup() {
    return _enableCollectionInspectionGroup;
  }

  bool getEnableMonitorBoardGroup() {
    return _enableMonitorBoardGroup;
  }

  bool getEnableDataCollection() {
    return _enableDataCollection;
  }

  bool getEnableDataInspection() {
    return _enableInspection;
  }

  bool getCanUseDataInspectionFeatures() {
    return defaultTargetPlatform != TargetPlatform.windows;
  }

  bool getEnableServerMonitorDevices() {
    return _enableServerMonitorDevices;
  }

  bool getEnableLocalMonitorDevices() {
    return _enableLocalMonitorDevices;
  }

  bool getShowScanFeatures() {
    return _enableCollectionInspectionGroup || _useLiteMode;
  }

  bool getShowDataCollectionFeatures() {
    return _useLiteMode;
  }

  bool getShowDataInspectionFeatures() {
    return getCanUseDataInspectionFeatures() && isLogin() && _enableInspection;
  }

  bool getShowReportFeatures() {
    return getShowDataCollectionFeatures() ||
        getShowDataInspectionFeatures() ||
        getShowMonitorBoardFeatures();
  }

  bool getShowMonitorBoardFeatures() {
    return _enableMonitorBoardGroup &&
        (getShowServerMonitorFeatures() || getShowLocalMonitorFeatures());
  }

  bool getShowServerMonitorFeatures() {
    return _enableMonitorBoardGroup && isLogin() && _enableServerMonitorDevices;
  }

  bool getShowLocalMonitorFeatures() {
    return _enableMonitorBoardGroup && _enableLocalMonitorDevices;
  }

  Future<bool> getSyncData() async {
    return _syncData;
  }

  int getThemeIndex() {
    return _themeIndex;
  }

  String getLanguageCode() {
    return (_languageCode.isEmpty)
        ? _getDefaultLanguageByRegion()
        : _languageCode;
  }

  String getConfigLanguageCode() {
    return (_configLanguageCode.isEmpty)
        ? _getDefaultLanguageByRegion()
        : _configLanguageCode;
  }

  // 根据区域获取默认语言
  String _getDefaultLanguageByRegion() {
    final List<ui.Locale> locales = ui.PlatformDispatcher.instance.locales;
    final ui.Locale systemLocale = locales.isNotEmpty
        ? locales.first
        : ui.PlatformDispatcher.instance.locale;
    final String? countryCode = systemLocale.countryCode;

    // 中国、新加坡、台湾、香港使用中文
    if (countryCode == 'CN' ||
        countryCode == 'SG' ||
        countryCode == 'TW' ||
        countryCode == 'HK') {
      return 'zh_CN';
    }

    // 其他国家使用英文
    return 'en_US';
  }

  /// 设置是否启用模拟设备
  Future<void> setEnableMockDevice(bool enableMockDevice) async {
    _enableMockDevice = enableMockDevice;
    await saveValue<bool>(_enableMockDeviceKey, _enableMockDevice);
    notifyListeners();
  }

  /// 获取是否启用模拟设备
  Future<bool> getEnableMockDevice() async {
    return _enableMockDevice;
  }

  /// 同步获取是否启用模拟设备
  bool getEnableMockDeviceSync() {
    return _enableMockDevice;
  }

  /// 设置是否启用BLE设备过滤
  Future<void> setEnableBleFilter(bool enableBleFilter) async {
    _enableBleFilter = enableBleFilter;
    await saveValue<bool>(_enableBleFilterKey, _enableBleFilter);
    notifyListeners();
  }

  /// 获取是否启用BLE设备过滤
  bool getEnableBleFilter() {
    return _enableBleFilter;
  }
}
