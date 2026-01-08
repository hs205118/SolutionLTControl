//有些配置绑定对应用户的继承自UserAwareProvider
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'user_aware_provider.dart';

class UserConfigProvider extends UserAwareProvider {
  ///是否允许启用巡检
  static const String _useLiteModeKey = 'use_lite_mode';

  ///是否允许启用巡检
  static const String _enableInspectionKey = 'enable_inspection';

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
  }

  Future<void> setEnableInspection(bool enableInspection) async {
    _enableInspection = enableInspection;
    await saveValue<bool>(_enableInspectionKey, _enableInspection);
    notifyListeners();
  }

  Future<void> setUseLiteMode(bool useLiteMode) async {
    if (_useLiteMode == useLiteMode) {
      return;
    }
    _useLiteMode = useLiteMode;
    await saveValue<bool>(_useLiteModeKey, _useLiteMode);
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
    if (!isLogin()) {
      //只要没登录就不允许巡检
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
    if (!isLogin()) {
      return false;
    }
    return _enableInspection;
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
