import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/presentation/collection/raw_data_monitor_screen.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import '../config/user_config_provider.dart';
import 'collection/device_monitor_screen.dart';
import 'scan/scan_page.dart';
import 'inspection/inspection_page.dart';
import 'monitor_board/monitor_board_page.dart';
import '../config/download_language_provider.dart';
import 'profile/profile_page.dart';
import 'report/report_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

enum _TabKey { scan, collection, inspection, report, monitor, profile }

class _HomePageState extends State<HomePage> {
  _TabKey _selectedTab = _TabKey.scan;

  void _onItemTappedKey(_TabKey key) {
    setState(() {
      _selectedTab = key;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final multiManager = context.read<MultiCommManager>();
    final appConfig = context.watch<UserConfigProvider>();
    final topSafeInset = MediaQuery.viewPaddingOf(context).top;
    final topContentGap = topSafeInset > 0 ? 8.0 : 0.0;

    // 动态组装页面与底部导航项
    final List<Widget> pages = [];
    final List<BottomNavigationBarItem> navItems = [];
    final List<_TabKey> keys = [];

    // 1) 扫码
    if (appConfig.getShowScanFeatures()) {
      pages.add(ScanPage(multi: multiManager));
      keys.add(_TabKey.scan);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.qr_code_scanner),
          label: lang.translate('scan'),
        ),
      );
    }

    //采集
    if (appConfig.getShowDataCollectionFeatures()) {
      if (appConfig.getUseLiteMode() == true) {
        pages.add(const RawDataMonitorScreen());
      } else {
        pages.add(const DeviceMonitorScreen());
      }
      keys.add(_TabKey.collection);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.sensors),
          label: lang.translate('collection'),
        ),
      );
    }

    // 3) 巡检（仅在登录且启用巡检时展示）  并且不是精简模式
    if (appConfig.getUseLiteMode() != true &&
        appConfig.getShowDataInspectionFeatures()) {
      pages.add(InspectionPage(multi: multiManager));
      keys.add(_TabKey.inspection);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.assignment_turned_in),
          label: lang.translate('inspection'),
        ),
      );
    }

    // 4) 报表
    final bool showReport = appConfig.getUseLiteMode()
        ? appConfig.getShowDataCollectionFeatures()
        : appConfig.getShowReportFeatures();
    if (showReport) {
      pages.add(ReportPage(multi: multiManager));
      keys.add(_TabKey.report);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.insert_chart),
          label: lang.translate('report'),
        ),
      );
    }

    // 5) 数据看板
    if (appConfig.getShowMonitorBoardFeatures()) {
      pages.add(MonitorBoardPage(multi: multiManager));
      keys.add(_TabKey.monitor);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.monitor_heart),
          label: lang.translate('mb.title'),
        ),
      );
    }

    // 6) 我的
    pages.add(Center(child: ProfilePage(multi: multiManager)));
    keys.add(_TabKey.profile);
    navItems.add(
      BottomNavigationBarItem(
        icon: const Icon(Icons.account_circle),
        label: lang.translate('profile'),
      ),
    );

    // 若页面数量因隐藏而减少，防止索引越界
    final int idx = keys.indexOf(_selectedTab);
    final int currentIndex = idx >= 0 ? idx : 0;

    return Scaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(top: topContentGap),
          child: Column(
            children: [
              Divider(
                height: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outline.withOpacity(0.16),
              ),
              Expanded(
                child: IndexedStack(
                  index: currentIndex, // 只切换显示，不销毁
                  children: pages,
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: navItems.length >= 2
          ? BottomNavigationBar(
              currentIndex: currentIndex,
              type: BottomNavigationBarType.fixed,
              selectedItemColor: Colors.blue,
              unselectedItemColor: Colors.grey,
              onTap: (i) => _onItemTappedKey(keys[i]),
              items: navItems,
            )
          : null,
    );
  }
}
