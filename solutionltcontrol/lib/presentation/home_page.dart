import 'dart:io';

import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/presentation/collection/lite_collection_page.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/local_connection_tab.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/server_native_tab.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import '../config/user_config_provider.dart';
import 'inspection/inspection_page.dart';
import '../config/download_language_provider.dart';
import 'profile/profile_page.dart';
import 'report/report_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

enum _TabKey {
  remoteCollection,
  localCollection,
  liteCollection,
  inspection,
  report,
  profile,
}

class _HomePageState extends State<HomePage> {
  _TabKey _selectedTab = _TabKey.remoteCollection;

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
    final user = context.watch<UserProvider>();
    final topSafeInset = MediaQuery.viewPaddingOf(context).top;
    final topContentGap = topSafeInset > 0 ? 8.0 : 0.0;

    // 动态组装页面与底部导航项
    final List<Widget> pages = [];
    final List<BottomNavigationBarItem> navItems = [];
    final List<_TabKey> keys = [];

    // 1) 本地采集（原数据看板-本地连接）
    if (appConfig.getShowLocalMonitorFeatures()) {
      pages.add(LocalConnectionMonitorTab(multi: multiManager));
      keys.add(_TabKey.localCollection);
      navItems.add(
        BottomNavigationBarItem(
          icon:
              Icon(Platform.isWindows ? Icons.usb : Icons.bluetooth_connected),
          label: lang.translate('mb.local_connection'),
        ),
      );
    }

    // 2) 远程采集（原数据看板-服务端连接）
    if (appConfig.getShowServerMonitorFeatures()) {
      pages.add(_RemoteCollectionPage(user: user, config: appConfig));
      keys.add(_TabKey.remoteCollection);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.cloud_sync),
          label: lang.translate('mb.server_connection'),
        ),
      );
    }

    // 3) 精简采集
    if (appConfig.getUseLiteMode()) {
      pages.add(LiteCollectionPage(multi: multiManager));
      keys.add(_TabKey.liteCollection);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.speed),
          label: lang.translate('lite_collection'),
        ),
      );
    }

    // 4) 巡检（仅在登录且启用巡检时展示）
    if (appConfig.getShowDataInspectionFeatures()) {
      pages.add(InspectionPage(multi: multiManager));
      keys.add(_TabKey.inspection);
      navItems.add(
        BottomNavigationBarItem(
          icon: const Icon(Icons.assignment_turned_in),
          label: lang.translate('inspection'),
        ),
      );
    }

    // 5) 报表
    final bool showReport = appConfig.getShowReportFeatures();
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
                color: Theme.of(context)
                    .colorScheme
                    .outline
                    .withValues(alpha: 0.16),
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

class _RemoteCollectionPage extends StatelessWidget {
  final UserProvider user;
  final UserConfigProvider config;

  const _RemoteCollectionPage({
    required this.user,
    required this.config,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    if (!user.isLoggedIn) {
      return _RemoteCollectionNotice(
        icon: Icons.login,
        title: lang.translate('not_logged_in'),
        message: lang.translate('click_to_login'),
      );
    }
    return FutureBuilder<bool>(
      future: config.getSyncData(),
      builder: (context, snapshot) {
        final syncEnabled = snapshot.data == true;
        if (!syncEnabled) {
          return _RemoteCollectionNotice(
            icon: Icons.cloud_off_outlined,
            title: lang.translate('mb_server.sync_disabled_title'),
            message: lang.translate('mb_server.sync_disabled_message'),
          );
        }
        return const ServerNativeMonitorTab();
      },
    );
  }
}

class _RemoteCollectionNotice extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _RemoteCollectionNotice({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
