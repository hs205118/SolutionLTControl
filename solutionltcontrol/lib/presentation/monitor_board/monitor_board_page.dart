import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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
    final user = context.watch<UserProvider>();
    final tabs = <Tab>[
      if (user.isLoggedIn) const Tab(text: '服务端设备本地控件版'),
      if (user.isLoggedIn) const Tab(text: '服务端设备网页版'),
      const Tab(text: '本地连接'),
    ];
    final pages = <Widget>[
      if (user.isLoggedIn) const ServerNativeMonitorTab(),
      if (user.isLoggedIn) const ServerWebMonitorTab(),
      LocalConnectionMonitorTab(multi: multi),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('监听看板'),
          bottom: TabBar(
            isScrollable: true,
            tabs: tabs,
          ),
        ),
        body: TabBarView(children: pages),
      ),
    );
  }
}
