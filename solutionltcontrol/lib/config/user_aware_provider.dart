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
  @protected
  bool isLogin() {
    return (_isLoggedIn && _currentUsername != null);
  }

  /// 获取存储键名（自动添加用户前缀）
  String _getStorageKey(String baseKey) {
    if (isLogin()) {
      return '$_userPrefix${_currentUsername}_$baseKey';
    }
    return '$_guestPrefix$baseKey';
  }

  String _getStorageKeyLogined(String baseKey) {
    return '$_userPrefix${_currentUsername}_$baseKey';
  }

  String _getStorageKeyUnLogin(String baseKey) {
    return '$_guestPrefix$baseKey';
  }

  Future<void> _migrateGuestValuesToUser(String username) async {
    if (username.trim().isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final guestKeys = prefs
        .getKeys()
        .where((key) => key.startsWith(_guestPrefix))
        .toList(growable: false);

    for (final guestKey in guestKeys) {
      final baseKey = guestKey.substring(_guestPrefix.length);
      if (baseKey.isEmpty) continue;
      final userKey = '$_userPrefix${username}_$baseKey';
      final value = prefs.get(guestKey);

      if (value is String) {
        await prefs.setString(userKey, value);
      } else if (value is bool) {
        await prefs.setBool(userKey, value);
      } else if (value is int) {
        await prefs.setInt(userKey, value);
      } else if (value is double) {
        await prefs.setDouble(userKey, value);
      } else if (value is List<String>) {
        await prefs.setStringList(userKey, value);
      }

      await prefs.remove(guestKey);
    }
  }

  /// 通用读取（按已登录优先，未登录兜底）
  Future<T?> getValue<T>(String key) async {
    final prefs = await SharedPreferences.getInstance();

    T? readTyped(String fullKey) {
      debugPrint("UserAwareProvider.readTyped: 读取键 $fullKey");
      if (T == String) return prefs.getString(fullKey) as T?;
      if (T == bool) return prefs.getBool(fullKey) as T?;
      if (T == int) return prefs.getInt(fullKey) as T?;
      if (T == double) return prefs.getDouble(fullKey) as T?;
      if (T == List<String>) return prefs.getStringList(fullKey) as T?;
      throw UnsupportedError('Unsupported type $T');
    }

    if (isLogin()) {
      //加载当前用户的，如果当前用户的没有配置则取读取未登录状态的数据
      final v = readTyped(_getStorageKeyLogined(key));
      if (v != null) return v;
    }
    return readTyped(_getStorageKeyUnLogin(key));
  }

  /// 通用保存（保存到当前“作用域”：登录用户或游客）
  Future<void> saveValue<T>(String key, T value) async {
    final prefs = await SharedPreferences.getInstance();
    final fullKey =
        isLogin() ? _getStorageKeyLogined(key) : _getStorageKeyUnLogin(key);

    if (value is String) {
      await prefs.setString(fullKey, value);
    } else if (value is bool) {
      await prefs.setBool(fullKey, value);
    } else if (value is int) {
      await prefs.setInt(fullKey, value);
    } else if (value is double) {
      await prefs.setDouble(fullKey, value);
    } else if (value is List<String>) {
      await prefs.setStringList(fullKey, value);
    } else {
      throw UnsupportedError('Unsupported type ${value.runtimeType}');
    }
  }

  /// 通用保存（保存到当前“作用域”：登录用户或游客）
  Future<void> removeValue<T>(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final fullKey =
        isLogin() ? _getStorageKeyLogined(key) : _getStorageKeyUnLogin(key);
    await prefs.remove(fullKey);
  }

  /// 可选：提供带默认值的读取
  Future<T> getValueOrDefault<T>(String key, T defaultValue) async {
    return (await getValue<T>(key)) ?? defaultValue;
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
    final oldIsLoggedIn = _isLoggedIn;
    _currentUsername = username;
    _isLoggedIn = isLoggedIn;

    if (isLoggedIn && username != null && username.isNotEmpty) {
      await _migrateGuestValuesToUser(username);
    }

    // 如果用户发生变化，或者登录状态发生变化，重新加载配置
    if (oldUsername != username || oldIsLoggedIn != isLoggedIn) {
      await onUserChanged();
      notifyListeners();
    }
  }

  /// 用户切换时的回调（子类重写以重新加载配置）
  Future<void> onUserChanged();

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
