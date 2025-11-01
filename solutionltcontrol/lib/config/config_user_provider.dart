import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ConfigUserProvider extends ChangeNotifier {
  ///启用巡检
  bool _enableInspection = true;

  ConfigUserProvider() {
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _enableInspection = prefs.getBool('enable_inspection') ?? _enableInspection;
  }

  Future<void> setEnableInspection(bool enableInspection) async {
    _enableInspection = enableInspection;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('enable_inspection', _enableInspection);
    notifyListeners();
  }

  Future<bool> getEnableInspection() async {
    return _enableInspection;
  }

  bool getShowInspectionFeatures(bool bLogin) {
    if (!bLogin) {
      return false;
    }
    return _enableInspection;
  }
}
