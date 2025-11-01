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
    await prefs.clear();

    notifyListeners();
  }

  // 启动时后台自动登录：读取本地令牌并尽量校验
  Future<void> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString('auth_token');
    final savedUser = prefs.getString('auth_userName');

    if (savedToken == null || savedToken.isEmpty) return;

    // 可选：向后端校验 token（如果没有该接口，可直接信任本地 token）
    try {
      final uri = Uri.parse('${AppConfig.instance.urlServer}/api/auth/me');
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
        _isLoggedIn = true;
        _username = savedUser;
        _token = savedToken;
        notifyListeners();
        return;
      }
    } catch (_) {
      // 忽略网络错误，走本地回退
    }

    // 回退：信任本地令牌
    _isLoggedIn = true;
    _username = savedUser;
    _token = savedToken;
    notifyListeners();
  }
}
