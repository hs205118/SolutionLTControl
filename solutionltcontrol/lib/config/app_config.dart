import 'dart:ui';
import 'dart:ui' as ui;

import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  // 单例
  AppConfig._privateConstructor();
  static final AppConfig instance = AppConfig._privateConstructor();

  //这个地址是固定的，不管任何用户这个地址都相同，不然没法登录
  static const String _urlServerKey = 'url_server';
  //String _urlServer = 'http://localhost:37297';
  String _urlServer = 'http://8.148.231.141:6688';
  String get urlServer => _urlServer;
  Future<void> setUrlServer(String url) async {
    _urlServer = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_urlServerKey, url);
  }

  // 内存缓存
  String _languageCode = '';
  String _configLanguageCode = '';
  int _themeIndex = 0;

  bool _syncData = false;

  //默认一个
  int _deviceQuantity = 1;

  // SharedPreferences 初始化
  Future<void> init() async {
    await setConfigLanguageCode('');
    await setLanguage('');

    final prefs = await SharedPreferences.getInstance();
    String strDefaultLanguageCode = _getDefaultLanguageByRegion();
    //如果配置数据没有则根据操作系统获取默认语言
    final languageCode = prefs.getString('language_code');
    _languageCode = (languageCode == null || languageCode.isEmpty)
        ? strDefaultLanguageCode
        : languageCode;

    final configLanguageCode = prefs.getString('config_language_code');
    _configLanguageCode =
        (configLanguageCode == null || configLanguageCode.isEmpty)
        ? strDefaultLanguageCode
        : configLanguageCode;

    _themeIndex = prefs.getInt('app_theme') ?? _themeIndex;
    _urlServer = prefs.getString(_urlServerKey) ?? _urlServer;

    _syncData = prefs.getBool('sync_data') ?? _syncData;
    _deviceQuantity = prefs.getInt('device_quantity') ?? _deviceQuantity;
  }

  // --------------------
  // Getter
  // --------------------
  String get languageCode => _languageCode;
  String get configLanguageCode => _configLanguageCode;
  int get themeIndex => _themeIndex;

  bool get syncData => _syncData;
  int get deviceQuantity => _deviceQuantity;
  // --------------------
  // Setter（同时写入 SharedPreferences）
  // --------------------

  Future<void> setConfigLanguageCode(String configLangaugeCode) async {
    _configLanguageCode = configLangaugeCode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('config_language_code', configLangaugeCode);
  }

  Future<void> setLanguage(String lang) async {
    _languageCode = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language_code', lang);
  }

  Future<void> setThemeIndex(int index) async {
    _themeIndex = index;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('app_theme', index);
  }

  Future<void> setSyncData(bool syncData) async {
    _syncData = syncData;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sync_data', _syncData);
  }

  Future<void> setDeviceQuantity(int quantity) async {
    _deviceQuantity = quantity;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('device_quantity', quantity);
  }

  Future<bool> getSyncData() async {
    return _syncData;
  }

  // 根据区域获取默认语言
  String _getDefaultLanguageByRegion() {
    Locale systemLocale = ui.window.locale;
    String? countryCode = systemLocale.countryCode;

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
}
