import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/presentation/report/widgets/raw_data_report_widget.dart';
import 'package:solutionltcontrol/config/user_provider.dart';

import 'server_report_cache_page.dart';
import 'report_source_visibility.dart';
import 'widgets/data_inspection_widget.dart';
import 'widgets/monitor_board_report_widget.dart';

import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

class ReportPage extends StatefulWidget {
  final MultiCommManager multi;

  const ReportPage({super.key, required this.multi});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage>
    with SingleTickerProviderStateMixin {
  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final userConfigProvider = context.watch<UserConfigProvider>();
    final user = context.watch<UserProvider>();
    final showSourceTabs = shouldShowReportSourceTabs(
      isLoggedIn: user.isLoggedIn,
      syncEnabled: userConfigProvider.isSyncDataEnabled,
    );

    if (!showSourceTabs) {
      return const _LocalReportCategories();
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Column(
          children: [
            TabBar(
              tabs: [
                Tab(text: lang.translate('report.source.server')),
                Tab(text: lang.translate('report.source.local')),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  ServerReportCachePage(),
                  _LocalReportCategories(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalReportCategories extends StatelessWidget {
  const _LocalReportCategories();

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();

    final tabs = [
      Tab(text: lang.translate('mb.local_connection')),
      Tab(text: lang.translate('lite_collection')),
      Tab(text: lang.translate('inspection')),
    ];
    const pages = <Widget>[
      MonitorBoardReportWidget.localAll(),
      RawDataReportWidget(),
      DataInspectionWidget(),
    ];

    if (pages.length > 1) {
      return DefaultTabController(
        length: pages.length,
        child: Scaffold(
          body: Column(
            children: [
              TabBar(tabs: tabs),
              const Expanded(child: TabBarView(children: pages)),
            ],
          ),
        ),
      );
    }

    return pages.first;
  }
}
