import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/global_keys.dart';
import 'package:solutionltcontrol/presentation/collection/lite_collection_page.dart';
import 'package:solutionltcontrol/presentation/common/windows_title_bar.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/local_connection_tab.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/server_native_tab.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import '../config/download_language_provider.dart';
import '../config/download_config_provider.dart';
import '../config/theme_provider.dart';
import '../config/user_config_provider.dart';
import 'inspection/inspection_page.dart';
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

class _HomeNavEntry {
  final _TabKey key;
  final Widget page;
  final IconData icon;
  final String label;

  const _HomeNavEntry({
    required this.key,
    required this.page,
    required this.icon,
    required this.label,
  });
}

class _HomePageState extends State<HomePage> {
  _TabKey _selectedTab = _TabKey.remoteCollection;

  void _onItemTappedKey(_TabKey key) {
    if (Platform.isWindows) {
      appNavigatorKey.currentState?.popUntil((route) {
        return route.isFirst;
      });
    }

    if (!mounted) return;
    if (key == _TabKey.profile) {
      // 修改时间：2026-07-06  修改原因：个人中心页在 IndexedStack 中可能复用，切换进入时也触发一次静默刷新，保证同账号多设备配置同步。
      unawaited(_refreshProfileConfigForProfileTab());
    }
    setState(() {
      _selectedTab = key;
    });
  }

  Future<void> _refreshProfileConfigForProfileTab() async {
    final userConfigProvider = context.read<UserConfigProvider>();
    final themeProvider = context.read<ThemeProvider>();
    final languageProvider = context.read<DownloadLanguageProvider>();
    final configProvider = context.read<DownloadConfigProvider>();
    await userConfigProvider.refreshProfileConfigFromServer();
    if (!mounted) return;
    themeProvider.setTheme(userConfigProvider.getThemeIndex());
    await languageProvider.changePackage(
          userConfigProvider.getLanguageCode(),
          userConfigProvider,
          false,
        );
    await configProvider.changePackage(
          userConfigProvider.getConfigLanguageCode(),
          userConfigProvider,
          false,
        );
  }

  @override
  void dispose() {
    if (Platform.isWindows) {
      WindowsTitleBarMenuRegistry.clear();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final multiManager = context.read<MultiCommManager>();
    final appConfig = context.watch<UserConfigProvider>();
    final user = context.watch<UserProvider>();
    final isWindows = Platform.isWindows;
    final topSafeInset = MediaQuery.viewPaddingOf(context).top;
    final topContentGap = !isWindows && topSafeInset > 0 ? 8.0 : 0.0;

    final entries = <_HomeNavEntry>[];

    if (appConfig.getShowLocalMonitorFeatures()) {
      entries.add(
        _HomeNavEntry(
          key: _TabKey.localCollection,
          page: LocalConnectionMonitorTab(multi: multiManager),
          icon: isWindows ? Icons.usb : Icons.bluetooth_connected,
          label: lang.translate('mb.local_connection'),
        ),
      );
    }

    if (appConfig.getShowServerMonitorFeatures()) {
      entries.add(
        _HomeNavEntry(
          key: _TabKey.remoteCollection,
          page: _RemoteCollectionPage(user: user, config: appConfig),
          icon: Icons.cloud_sync,
          label: lang.translate('mb.server_connection'),
        ),
      );
    }

    if (appConfig.getUseLiteMode()) {
      entries.add(
        _HomeNavEntry(
          key: _TabKey.liteCollection,
          page: LiteCollectionPage(multi: multiManager),
          icon: Icons.speed,
          label: lang.translate('lite_collection'),
        ),
      );
    }

    if (appConfig.getShowDataInspectionFeatures()) {
      entries.add(
        _HomeNavEntry(
          key: _TabKey.inspection,
          page: InspectionPage(multi: multiManager),
          icon: Icons.assignment_turned_in,
          label: lang.translate('inspection'),
        ),
      );
    }

    if (appConfig.getShowReportFeatures()) {
      entries.add(
        _HomeNavEntry(
          key: _TabKey.report,
          page: ReportPage(multi: multiManager),
          icon: Icons.insert_chart,
          label: lang.translate('report'),
        ),
      );
    }

    entries.add(
      _HomeNavEntry(
        key: _TabKey.profile,
        page: Center(child: ProfilePage(multi: multiManager)),
        icon: Icons.account_circle,
        label: lang.translate('profile'),
      ),
    );

    final keys = entries.map((entry) => entry.key).toList(growable: false);
    final pages = entries.map((entry) => entry.page).toList(growable: false);
    final idx = keys.indexOf(_selectedTab);
    final currentIndex = idx >= 0 ? idx : 0;
    final currentKey = keys[currentIndex];

    if (isWindows) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        WindowsTitleBarMenuRegistry.show(
          WindowsTitleBarMenuData(
            title: lang.translate('app_name'),
            tabs: [
              for (final entry in entries)
                WindowsTitleBarTabItem(
                  icon: entry.icon,
                  label: entry.label,
                  selected: entry.key == currentKey,
                  onTap: () => _onItemTappedKey(entry.key),
                ),
            ],
          ),
        );
      });
    }

    return Scaffold(
      body: SafeArea(
        top: !isWindows,
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(top: topContentGap),
          child: Column(
            children: [
              if (!isWindows)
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
                  index: currentIndex,
                  children: pages,
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: !isWindows && entries.length >= 2
          ? BottomNavigationBar(
              currentIndex: currentIndex,
              type: BottomNavigationBarType.fixed,
              selectedItemColor: Colors.blue,
              unselectedItemColor: Colors.grey,
              onTap: (i) => _onItemTappedKey(keys[i]),
              items: [
                for (final entry in entries)
                  BottomNavigationBarItem(
                    icon: Icon(entry.icon),
                    label: entry.label,
                  ),
              ],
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
