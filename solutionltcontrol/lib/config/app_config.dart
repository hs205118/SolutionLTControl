import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  // 单例
  AppConfig._privateConstructor();
  static final AppConfig instance = AppConfig._privateConstructor();

  // 内存缓存
  String _language = 'en';
  int _themeIndex = 0;
  //String _urlServer = 'http://localhost:37297';
  String _urlServer = 'http://8.148.231.141:6688';
  bool _syncData = false;

  // SharedPreferences 初始化
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _language = prefs.getString('app_language') ?? _language;
    _themeIndex = prefs.getInt('app_theme') ?? _themeIndex;
    _urlServer = prefs.getString('url_server') ?? _urlServer;
    _syncData = prefs.getBool('sync_data') ?? _syncData;
  }

  // --------------------
  // Getter
  // --------------------
  String get language => _language;
  int get themeIndex => _themeIndex;
  String get urlServer => _urlServer;
  bool get syncData => _syncData;

  // --------------------
  // Setter（同时写入 SharedPreferences）
  // --------------------
  Future<void> setLanguage(String lang) async {
    _language = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_language', lang);
  }

  Future<void> setThemeIndex(int index) async {
    _themeIndex = index;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('app_theme', index);
  }

  Future<void> setUrlServer(String url) async {
    _urlServer = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('url_server', url);
  }

  Future<void> setSyncData(bool syncData) async {
    _syncData = syncData;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sync_data', _syncData);
  }

  Future<bool> getSyncData() async {
    return _syncData;
  }
}
