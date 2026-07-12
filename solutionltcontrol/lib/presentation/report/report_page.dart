import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/presentation/report/widgets/raw_data_report_widget.dart';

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

    final tabs = <Tab>[];
    final pages = <Widget>[];
    if (userConfigProvider.getShowLocalMonitorFeatures()) {
      tabs.add(Tab(text: lang.translate('mb.local_connection')));
      pages.add(const MonitorBoardReportWidget.localAll());
    }
    if (userConfigProvider.getShowServerMonitorFeatures()) {
      tabs.add(Tab(text: lang.translate('mb.server_connection')));
      pages.add(const MonitorBoardReportWidget.serverAll());
    }
    if (userConfigProvider.getShowDataCollectionFeatures()) {
      tabs.add(Tab(text: lang.translate('lite_collection')));
      pages.add(const RawDataReportWidget());
    }
    // 修改时间：2026-07-12  修改原因：Windows 只禁用巡检采集操作，不应禁止已登录且开启巡检的用户查看巡检报告；此处使用独立的报告可见性判断。
    if (userConfigProvider.getShowDataInspectionReportFeatures()) {
      tabs.add(Tab(text: lang.translate('inspection')));
      pages.add(const DataInspectionWidget());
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
