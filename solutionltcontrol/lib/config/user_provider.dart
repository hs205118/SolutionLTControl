import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}
