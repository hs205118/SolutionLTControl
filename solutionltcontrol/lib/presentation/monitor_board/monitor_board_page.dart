import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import 'widgets/local_connection_tab.dart';
import 'widgets/server_native_tab.dart';

class MonitorBoardPage extends StatelessWidget {
  final MultiCommManager multi;

  const MonitorBoardPage({super.key, required this.multi});

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final user = context.watch<UserProvider>();
    final config = context.watch<UserConfigProvider>();
    final showServerFeature = user.isLoggedIn &&
        config.getEnableMonitorBoardGroup() &&
        config.getEnableServerMonitorDevices();
    final showServerTab = showServerFeature;
    final tabs = <Tab>[
      if (showServerTab) Tab(text: lang.translate('mb.server_connection')),
      //if (user.isLoggedIn && config.getShowServerMonitorFeatures())
      //Tab(text: lang.translate('service.device_web_version')),
      if (config.getShowLocalMonitorFeatures())
        Tab(text: lang.translate('mb.local_connection')),
    ];
    final pages = <Widget>[
      if (showServerTab)
        FutureBuilder<bool>(
          future: config.getSyncData(),
          builder: (context, snapshot) {
            final syncEnabled = snapshot.data == true;
            if (!syncEnabled) {
              return _SyncDisabledServerMonitorNotice(lang: lang);
            }
            return const ServerNativeMonitorTab();
          },
        ),
      //if (user.isLoggedIn && config.getShowServerMonitorFeatures())
      //const ServerWebMonitorTab(),
      if (config.getShowLocalMonitorFeatures())
        LocalConnectionMonitorTab(multi: multi),
    ];
    if (tabs.isEmpty) {
      return Scaffold(
        body: Center(child: Text(lang.translate('mb.no_enabled_features'))),
      );
    }
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        body: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabs: tabs,
            ),
            Expanded(child: TabBarView(children: pages)),
          ],
        ),
      ),
    );
  }
}

class _SyncDisabledServerMonitorNotice extends StatelessWidget {
  final DownloadLanguageProvider lang;

  const _SyncDisabledServerMonitorNotice({required this.lang});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              lang.translate('mb_server.sync_disabled_title'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              lang.translate('mb_server.sync_disabled_message'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
