import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import 'widgets/local_connection_tab.dart';
import 'widgets/server_native_tab.dart';
import 'widgets/server_web_tab.dart';

class MonitorBoardPage extends StatelessWidget {
  final MultiCommManager multi;

  const MonitorBoardPage({super.key, required this.multi});

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final user = context.watch<UserProvider>();
    final config = context.watch<UserConfigProvider>();
    final tabs = <Tab>[
      if (user.isLoggedIn && config.getShowServerMonitorFeatures())
        Tab(text: lang.translate('mb.server_connection')),
      //if (user.isLoggedIn && config.getShowServerMonitorFeatures())
      //Tab(text: lang.translate('service.device_web_version')),
      if (config.getShowLocalMonitorFeatures()) Tab(text: lang.translate('mb.local_connection')),
    ];
    final pages = <Widget>[
      if (user.isLoggedIn && config.getShowServerMonitorFeatures())
        const ServerNativeMonitorTab(),
      //if (user.isLoggedIn && config.getShowServerMonitorFeatures())
      //const ServerWebMonitorTab(),
      if (config.getShowLocalMonitorFeatures())
        LocalConnectionMonitorTab(multi: multi),
    ];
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
