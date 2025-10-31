import 'package:flutter/material.dart';
import 'app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  int _themeIndex = 0;
  int get themeIndex => _themeIndex;

  ThemeData get theme => AppThemes.themes[_themeIndex];

  void setTheme(int index) {
    if (index >= AppThemes.themes.length || index < 0) {
      index = 0; // 默认回退到第一个主题
    }
    _themeIndex = index;
    notifyListeners();
  }
}
