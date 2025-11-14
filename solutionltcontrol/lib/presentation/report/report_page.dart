import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/presentation/report/widgets/raw_data_report_widget.dart';

import 'widgets/data_collection_widget.dart';
import 'widgets/data_inspection_widget.dart';

import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

class ReportPage extends StatefulWidget {
  final MultiCommManager multi;

  const ReportPage({super.key, required this.multi});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage>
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
    final lang = context.watch<DownloadLanguageProvider>();
    UserConfigProvider userConfigProvider = context.watch<UserConfigProvider>();

    if (userConfigProvider.getUseLiteMode()) {
      // 精简模式下不显示巡检功能
      return Scaffold(
        appBar: AppBar(title: Text(lang.translate('report.title'))),
        body: const RawDataReportWidget(),
      );
    }

    //非精简模式
    bool bShowInspection = userConfigProvider.getShowInspectionFeatures();
    if (bShowInspection) {
      return DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(lang.translate('report.title')),
            bottom: TabBar(
              tabs: [
                Tab(text: lang.translate('report.tab.data_collection')),
                Tab(text: lang.translate('report.tab.data_inspection')),
              ],
            ),
          ),
          body: const TabBarView(
            children: [DataCollectionWidget(), DataInspectionWidget()],
          ),
        ),
      );
    } else {
      //如果不支持巡检则直接显示页面
      return Scaffold(
        appBar: AppBar(title: Text(lang.translate('report.title'))),
        body: const DataCollectionWidget(),
      );
    }
  }
}
