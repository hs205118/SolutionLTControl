import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import '../config/app_config.dart';
import '../config/config_provider.dart';
import '../config/config_user_provider.dart';
import '../config/user_provider.dart';
import 'collection/device_monitor_screen.dart';
import 'scan/scan_page.dart';
import 'inspection/inspection_page.dart';
import '../../config/language_provider.dart';
import 'profile/profile_page.dart';
import 'report/report_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

enum _TabKey { scan, collection, inspection, report, profile }

class _HomePageState extends State<HomePage> {
  _TabKey _selectedTab = _TabKey.scan;

  void _onItemTappedKey(_TabKey key) {
    setState(() {
      _selectedTab = key;
    });
  }

  @override
  Widget build(BuildContext context) {
    final languageProvider = context.watch<LanguageProvider>();
    final multiManager = context.read<MultiCommManager>();
    final userProvider = context.watch<UserProvider>();
    final appConfig = context.watch<ConfigUserProvider>();

    final bool isLoggedIn = userProvider.isLoggedIn;
    final bool showInspectionFeatures = appConfig.getShowInspectionFeatures(
      isLoggedIn,
    );

    // 动态组装页面与底部导航项
    final List<Widget> pages = [];
    final List<BottomNavigationBarItem> navItems = [];
    final List<_TabKey> keys = [];

    // 1) 扫码
    pages.add(Center(child: ScanPage(multi: multiManager)));
    keys.add(_TabKey.scan);
    navItems.add(
      BottomNavigationBarItem(
        icon: const Icon(Icons.qr_code_scanner),
        label: languageProvider.translate('scan'),
      ),
    );

    //采集
    pages.add(const Center(child: DeviceMonitorScreen()));
    keys.add(_TabKey.collection);
    navItems.add(
      BottomNavigationBarItem(
        icon: const Icon(Icons.sensors),
        label: languageProvider.translate('collection'),
      ),
    );

    // 3) 巡检（仅在登录且启用巡检时展示）
    if (showInspectionFeatures) {
      pages.add(Center(child: InspectionPage(multi: multiManager)));
      keys.add(_TabKey.inspection);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.assignment_turned_in),
          label: languageProvider.translate('inspection'),
        ),
      );
    }

    // 4) 报表（始终显示；如需也受控，可同上处理）
    pages.add(Center(child: ReportPage(multi: multiManager)));
    keys.add(_TabKey.report);
    navItems.add(
      BottomNavigationBarItem(
        icon: const Icon(Icons.insert_chart),
        label: languageProvider.translate('report'),
      ),
    );

    // 5) 我的
    pages.add(Center(child: ProfilePage(multi: multiManager)));
    keys.add(_TabKey.profile);
    navItems.add(
      BottomNavigationBarItem(
        icon: const Icon(Icons.account_circle),
        label: languageProvider.translate('profile'),
      ),
    );

    // 若页面数量因隐藏而减少，防止索引越界
    final int idx = keys.indexOf(_selectedTab);
    final int currentIndex = idx >= 0 ? idx : 0;

    return Scaffold(
      body: IndexedStack(
        index: currentIndex, // 只切换显示，不销毁
        children: pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        onTap: (i) => _onItemTappedKey(keys[i]),
        items: navItems,
      ),
    );
  }
}
