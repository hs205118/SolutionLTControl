import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../../config/download_language_provider.dart';
import 'alarm_settings_page.dart';
import 'ignore_settings_page.dart';

class SettingConfigPage extends StatefulWidget {
  final MultiCommManager multi;

  const SettingConfigPage({super.key, required this.multi});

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
    final lang = context.read<DownloadLanguageProvider>();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(lang.translate('config_settings')),
          bottom: TabBar(
            tabs: [
              Tab(text: lang.translate('alert_settings')),
              Tab(text: lang.translate('ignore_settings')),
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
