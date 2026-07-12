// user_provider.dart - 添加配置同步
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/user_aware_provider.dart';
import 'package:solutionltcontrol/core/utils/global_keys.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/services/api/auth_expiration.dart';
import 'package:solutionltcontrol/services/security/token_storage.dart';

class UserProvider extends ChangeNotifier {
  final Future<void> Function(String userCode) _purgeUserData;
  String? _username = "";
  String? _userCode = "";
  String? _token;
  bool _isLoggedIn = false;
  DateTime? _lastAuthExpiredPromptAt;

  // 需要监听用户状态的配置提供者列表
  final List<UserAwareProvider> _watchers = [];

  String? get username => _username;
  String? get userCode => _userCode;
  String? get token => _token;
  bool get isLoggedIn => _isLoggedIn;

  /// 注册需要监听用户状态的配置提供者
  void registerWatcher(UserAwareProvider watcher) {
    if (!_watchers.contains(watcher)) {
      _watchers.add(watcher);
    }
  }

  /// 通知所有监听者用户状态已变化
  Future<void> _notifyWatchers() async {
    for (final watcher in _watchers) {
      await watcher.updateUserState(_username, _isLoggedIn);
    }
  }

  UserProvider({
    required Future<void> Function(String userCode) purgeUserData,
  }) : _purgeUserData = purgeUserData;

  Future<void> _loadUserInfo() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    _username = prefs.getString('username');
    _userCode = prefs.getString('userCode');
    _token = null;
    _isLoggedIn = _token != null;
    await _notifyWatchers();
    notifyListeners();
  }

  Future<void> login(String userCode, String username, String token,
      {Object? profileConfig}) async {
    _username = username;
    _userCode = userCode;
    _token = token;
    _isLoggedIn = true;

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('userCode', userCode);
    await prefs.setString('username', username);
    await TokenStorage.write(token);

    await _notifyWatchers();
    await _applyRemoteProfileConfig(profileConfig);
    notifyListeners();
  }

  Future<void> logout() async {
    // 修改时间：2026-07-11  修改原因：退出登录前必须使用当前 userCode
    // 精确清理该账号在当前手机的采集报告等缓存；先清空登录态会丢失
    // 用户标识，并可能误删未登录或其他账号的数据。
    final loggingOutUserCode = _userCode?.trim();
    final loggingOutUsername = _username;
    if (loggingOutUserCode != null && loggingOutUserCode.isNotEmpty) {
      await _purgeUserData(loggingOutUserCode);
    }
    await clearLocalAccountArtifacts(username: loggingOutUsername);

    _username = null;
    _userCode = null;
    _token = null;
    _isLoggedIn = false;

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('userCode');
    await prefs.remove('username');
    await TokenStorage.delete();

    await _notifyWatchers();
    notifyListeners();
  }

  Future<void> handleAuthExpired() async {
    final hadLoginState = _isLoggedIn || (_token?.isNotEmpty ?? false);
    if (hadLoginState) {
      await logout();
    }
    _showAuthExpiredPrompt();
  }

  void _showAuthExpiredPrompt() {
    final now = DateTime.now();
    final last = _lastAuthExpiredPromptAt;
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _lastAuthExpiredPromptAt = now;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final messenger = appScaffoldMessengerKey.currentState;
      if (messenger == null) return;
      messenger.clearSnackBars();
      messenger.showSnackBar(
        const SnackBar(content: Text(authExpiredMessage)),
      );
    });
  }

  // 修改时间：2026-06-04  修改原因：账号删除后清理本地缓存（包含用户作用域配置与设备台账缓存）
  /// 清理本地账号相关缓存数据，包括用户作用域配置和设备台账缓存。
  Future<void> clearLocalAccountArtifacts({String? username}) async {
    final prefs = await SharedPreferences.getInstance();
    final targetUsername = username ?? _username;

    if (targetUsername != null && targetUsername.isNotEmpty) {
      final prefix = 'user_${targetUsername}_';
      final keysToRemove = prefs
          .getKeys()
          .where((key) => key.startsWith(prefix))
          .toList(growable: false);
      for (final key in keysToRemove) {
        await prefs.remove(key);
      }
    }

    await prefs.remove('device_registry_cache_v1');
  }

  Future<void> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final savedToken = await TokenStorage.read();
    final savedUser = prefs.getString('username');
    final savedUserCode = prefs.getString('userCode');
    if (savedToken == null || savedToken.isEmpty) {
      await _loadUserInfo();
      return;
    }

    try {
      final uri = Uri.parse(
        '${AppConfig.instance.urlServer}/api/auth/authToken',
      );
      final resp = await http.get(
        uri,
        headers: {
          'Authorization': 'Bearer $savedToken',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 8));

      if (resp.statusCode == 200) {
        final text = utf8.decode(resp.bodyBytes, allowMalformed: true);
        if (!text.trimLeft().startsWith('{')) {
          Log.w('[UserProvider] authToken returned non-JSON response');
          return;
        }
        final Map<String, dynamic> body =
            (jsonDecode(text) as Map).cast<String, dynamic>();
        final bool ok = (body['Success'] == true);
        if (ok) {
          final serverUserName = body['UserName'] as String?;
          final serverUserCode = body['UserCode'] as String?;
          final serverToken = body['Token'] as String?;
          final refreshedToken =
              serverToken?.isNotEmpty == true ? serverToken! : savedToken;
          final resolvedUserName = serverUserName?.isNotEmpty == true
              ? serverUserName!
              : (savedUser ?? '');
          final resolvedUserCode = serverUserCode?.isNotEmpty == true
              ? serverUserCode!
              : (savedUserCode ?? '');
          _isLoggedIn = true;
          _username = resolvedUserName;
          _userCode = resolvedUserCode;
          _token = refreshedToken;

          await prefs.setString('username', resolvedUserName);
          await prefs.setString('userCode', resolvedUserCode);
          await TokenStorage.write(refreshedToken);

          await _notifyWatchers();
          await _applyRemoteProfileConfig(body['ProfileConfig']);
          notifyListeners();
          debugPrint("登录校验通过，token已刷新");
          return;
        } else {
          await logout();
          return;
        }
      } else {
        await _loadUserInfo();
        _isLoggedIn = false;
        _token = null;
        await _notifyWatchers();
        notifyListeners();
        return;
      }
    } catch (_) {
      await _loadUserInfo();
      _isLoggedIn = false;
      _token = null;
      await _notifyWatchers();
      notifyListeners();
      return;
    }
  }

  Future<void> _applyRemoteProfileConfig(Object? profileConfig) async {
    // 修改时间：2026-07-06  修改原因：登录和 token 校验会返回账号级个人中心配置，需要转交给配置 Provider 静默应用。
    if (profileConfig == null) return;
    for (final watcher in _watchers) {
      if (watcher is UserConfigProvider) {
        await watcher.applyRemoteProfileConfig(profileConfig);
      }
    }
  }
}
