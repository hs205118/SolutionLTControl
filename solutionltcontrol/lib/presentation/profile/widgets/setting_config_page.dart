import 'package:flutter/material.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'alarm_settings_page.dart';
import 'ignore_settings_page.dart';
import 'alarm_settings_page.dart';

class SettingConfigPage extends StatefulWidget {
  final MultiCommManager multi;

  const SettingConfigPage({Key? key, required this.multi}) : super(key: key);

  @override
  State<SettingConfigPage> createState() => _SettingConfigState();
}

class _SettingConfigState extends State<SettingConfigPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("配置设置"),
          bottom: const TabBar(
            tabs: [
              Tab(text: "预警设置"),
              Tab(text: "忽略设置"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            AlarmSettingsPage(multi: widget.multi),
            IgnoreSettingsPage(multi: widget.multi),
          ],
        ),
      ),
    );
  }
}
