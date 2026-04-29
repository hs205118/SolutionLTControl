import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  // 单例
  AppConfig._privateConstructor();
  static final AppConfig instance = AppConfig._privateConstructor();

  //这个地址是固定的，不管任何用户这个地址都相同，不然没法登录
  static const String _urlServerKey = 'url_server';
  //String _urlServer = 'http://localhost:6688';
  //String _urlServer = 'http://192.168.1.15:6688';
  //String _urlServer = 'http://8.148.231.141:6688';
  String _urlServer = 'https://meterhelper.cn';
  String get urlServer => _urlServer;
  Future<void> setUrlServer(String url) async {
    _urlServer = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_urlServerKey, url);
  }

  // 内存缓存

  // SharedPreferences 初始化
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _urlServer = prefs.getString(_urlServerKey) ?? _urlServer;
  }
}
