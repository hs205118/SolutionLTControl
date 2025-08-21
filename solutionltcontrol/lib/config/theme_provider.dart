import 'package:flutter/material.dart';
import 'app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  int _themeIndex = 2;
  int get themeIndex => _themeIndex;

  ThemeData get theme => AppThemes.themes[_themeIndex];

  void setTheme(int index) {
    _themeIndex = index;
    notifyListeners();
  }
}
