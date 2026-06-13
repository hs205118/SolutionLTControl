import 'package:flutter/material.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import 'widgets/local_connection_tab.dart';
import 'widgets/server_native_tab.dart';
import 'widgets/server_web_tab.dart';

class MonitorBoardPage extends StatelessWidget {
  final MultiCommManager multi;

  const MonitorBoardPage({super.key, required this.multi});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('监听看板'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: '服务端设备本地控件版'),
              Tab(text: '服务端设备网页版'),
              Tab(text: '本地连接'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const ServerNativeMonitorTab(),
            const ServerWebMonitorTab(),
            LocalConnectionMonitorTab(multi: multi),
          ],
        ),
      ),
    );
  }
}
