// user_aware_provider.dart - 用户感知配置基类
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 用户感知配置提供者基类
/// 自动根据用户登录状态管理不同的配置
abstract class UserAwareProvider extends ChangeNotifier {
  static const String _guestPrefix = 'guest_';
  static const String _userPrefix = 'user_';

  String? _currentUsername;
  bool _isLoggedIn = false;

  /// 当前用户名
  String? get currentUsername => _currentUsername;

  /// 是否已登录
  bool get isLoggedIn => _isLoggedIn;

  /// 获取存储键名（自动添加用户前缀）
  String _getStorageKey(String baseKey) {
    if (_isLoggedIn && _currentUsername != null) {
      return '$_userPrefix${_currentUsername}_$baseKey';
    }
    return '$_guestPrefix$baseKey';
  }

  /// 初始化用户信息
  Future<void> initializeUser() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUsername = prefs.getString('username');
    _isLoggedIn = _currentUsername != null;
  }

  /// 更新用户登录状态（由 UserProvider 调用）
  Future<void> updateUserState(String? username, bool isLoggedIn) async {
    final oldUsername = _currentUsername;
    _currentUsername = username;
    _isLoggedIn = isLoggedIn;

    // 如果用户发生变化，重新加载配置
    if (oldUsername != username) {
      await onUserChanged();
      notifyListeners();
    }
  }

  /// 用户切换时的回调（子类重写以重新加载配置）
  Future<void> onUserChanged();

  /// 保存字符串配置
  Future<void> saveString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_getStorageKey(key), value);
  }

  /// 读取字符串配置
  Future<String?> getString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_getStorageKey(key));
  }

  /// 保存布尔配置
  Future<void> saveBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_getStorageKey(key), value);
  }

  /// 读取布尔配置
  Future<bool?> getBool(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_getStorageKey(key));
  }

  /// 删除配置
  Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_getStorageKey(key));
  }

  /// 清除当前用户的所有配置
  Future<void> clearUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = _getStorageKey('');
    final keys = prefs.getKeys().where((key) => key.startsWith(prefix));
    for (final key in keys) {
      await prefs.remove(key);
    }
  }
}
