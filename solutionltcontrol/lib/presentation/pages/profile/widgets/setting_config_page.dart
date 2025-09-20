import 'package:flutter/material.dart';
import 'alarm_settings_page.dart';
import 'ignore_settings_page.dart';
import 'alarm_settings_2_page.dart';

class SettingConfigPage extends StatefulWidget {
  const SettingConfigPage({Key? key}) : super(key: key);

  @override
  State<SettingConfigPage> createState() => _SettingConfigState();
}

class _SettingConfigState extends State<SettingConfigPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("配置设置"),
          bottom: const TabBar(
            tabs: [
              Tab(text: "预警设置"),
              Tab(text: "忽略设置"),
              Tab(text: "忽略设置(样式2)"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            AlarmSettingsPage(),
            IgnoreSettingsPage(),
            AlarmSettings2Page(),
          ],
        ),
      ),
    );
  }
}
