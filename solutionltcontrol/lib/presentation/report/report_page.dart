import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/presentation/report/widgets/raw_data_report_widget.dart';

import 'widgets/data_collection_widget.dart';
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
    UserConfigProvider userConfigProvider = context.watch<UserConfigProvider>();

    if (userConfigProvider.getUseLiteMode()) {
      if (!userConfigProvider.getShowDataCollectionFeatures()) {
        return Scaffold(
          body: Center(
              child: Text(lang.translate('report.enable_collection_hint'))),
        );
      }
      // 精简模式下不显示巡检功能
      return const Scaffold(body: RawDataReportWidget());
    }

    final tabs = <Tab>[];
    final pages = <Widget>[];

    if (userConfigProvider.getShowDataCollectionFeatures()) {
      tabs.add(Tab(text: lang.translate('report.tab.data_collection')));
      pages.add(const DataCollectionWidget());
    }
    if (userConfigProvider.getShowDataInspectionFeatures()) {
      tabs.add(Tab(text: lang.translate('report.tab.data_inspection')));
      pages.add(const DataInspectionWidget());
    }
    if (userConfigProvider.getShowMonitorBoardFeatures()) {
      tabs.add(const Tab(text: '看板'));
      pages.add(const MonitorBoardReportWidget());
    }

    if (pages.length > 1) {
      return DefaultTabController(
        length: pages.length,
        child: Scaffold(
          body: Column(
            children: [
              TabBar(tabs: tabs),
              Expanded(child: TabBarView(children: pages)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: pages.isNotEmpty
          ? pages.first
          : Center(
              child: Text(
                  lang.translate('report.enable_collection_inspection_hint'))),
    );
  }
}
