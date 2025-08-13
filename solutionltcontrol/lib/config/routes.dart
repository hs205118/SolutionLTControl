import 'package:flutter/material.dart';
import '../presentation/pages/home/home_page.dart';
import '../presentation/pages/chart/chart_page.dart';
//import '../presentation/pages/history/history_page.dart';
//import '../presentation/pages/settings/settings_page.dart';

class AppRoutes {
  static const String home = '/';
  static const String chart = '/chart';
  static const String history = '/history';
  static const String settings = '/settings';

  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case home:
        return MaterialPageRoute(builder: (_) => const HomePage());
      case chart:
        return MaterialPageRoute(builder: (_) => const ChartPage());
      //case history:
      //return MaterialPageRoute(builder: (_) => const HistoryPage());
      //case settings:
      //return MaterialPageRoute(builder: (_) => const SettingsPage());
      default:
        return MaterialPageRoute(
          builder: (_) => const Scaffold(body: Center(child: Text('页面未找到'))),
        );
    }
  }
}
