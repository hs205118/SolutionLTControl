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

  String _configLanguageCode = '';

  // SharedPreferences 初始化
  Future<void> init() async {
    await setConfigLanguageCode('');

    final prefs = await SharedPreferences.getInstance();
    //如果配置数据没有则根据操作系统获取默认语言
    final languageCode = prefs.getString('language_code');
    String strDefaultLanguageCode = "zh_CN";

    final configLanguageCode = prefs.getString('config_language_code');
    _configLanguageCode =
        (configLanguageCode == null || configLanguageCode.isEmpty)
        ? strDefaultLanguageCode
        : configLanguageCode;

    _urlServer = prefs.getString(_urlServerKey) ?? _urlServer;
  }

  // --------------------
  // Getter
  // --------------------
  String get configLanguageCode => _configLanguageCode;

  // --------------------
  // Setter（同时写入 SharedPreferences）
  // --------------------

  Future<void> setConfigLanguageCode(String configLangaugeCode) async {
    _configLanguageCode = configLangaugeCode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('config_language_code', configLangaugeCode);
  }
}
