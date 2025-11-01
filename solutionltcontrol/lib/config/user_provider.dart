import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:http/http.dart' as http;

// 用户状态管理器
class UserProvider extends ChangeNotifier {
  String? _username;
  String? _token;
  bool _isLoggedIn = false;

  String? get username => _username;
  String? get token => _token;
  bool get isLoggedIn => _isLoggedIn;

  UserProvider() {
    _loadUserInfo();
  }

  Future<void> _loadUserInfo() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    _username = prefs.getString('username');
    _token = null; //prefs.getString('token');
    _isLoggedIn = _token != null;
    notifyListeners();
  }

  Future<void> login(String username, String token) async {
    _username = username;
    _token = token;
    _isLoggedIn = true;

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('username', username);
    await prefs.setString('token', token);

    notifyListeners();
  }

  Future<void> logout() async {
    _username = null;
    _token = null;
    _isLoggedIn = false;

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('username');
    await prefs.remove('token');
    notifyListeners();
  }

  // 启动时后台自动登录：读取本地令牌并尽量校验
  // ...existing code...
  Future<void> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString('token');
    final savedUser = prefs.getString('username');

    if (savedToken == null || savedToken.isEmpty) return;

    try {
      final uri = Uri.parse(
        '${AppConfig.instance.urlServer}/api/auth/authToken',
      );
      final resp = await http
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $savedToken',
              'Content-Type': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        // 服务器约定：始终 200，但 Success 为真假
        final Map<String, dynamic> body = jsonDecode(resp.body);
        final bool ok = (body['Success'] == true);
        if (ok) {
          // 可使用后端返回的 UserName 覆盖显示名
          final serverUserName = body['UserName'] as String?;
          _isLoggedIn = true;
          _username = serverUserName?.isNotEmpty == true
              ? serverUserName
              : savedUser;
          _token = savedToken;
          notifyListeners();

          debugPrint("登录校验通过");
          return;
        } else {
          // Token 无效或过期：登出并清除本地缓存
          await logout();
          return;
        }
      } else {
        // 非 200 视为失败：可选择保留本地登录或登出
        // 方案A（严格）：登出
        await logout();
        return;
        // 方案B（离线信任本地）：保留本地登录
        // _isLoggedIn = true; _username = savedUser; _token = savedToken; notifyListeners(); return;
      }
    } catch (_) {
      // 网络异常：按需选择策略
      // 方案A（离线可用）：信任本地登录
      _isLoggedIn = true;
      _username = savedUser;
      _token = savedToken;
      notifyListeners();
      return;
      // 方案B（严格安全）：登出
      // await logout();
      // return;
    }
  }
}
