import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';

import 'widgets/data_collection_widget.dart';
import 'widgets/data_inspection_widget.dart';
import 'widgets/report_data_collection_widget.dart';
import 'widgets/report_data_inspection_widget.dart';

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
    UserConfigProvider userConfigProvider = context.watch<UserConfigProvider>();
    bool bShowInspection = userConfigProvider.getShowInspectionFeatures();
    if (bShowInspection) {
      return DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text("报表"),
            bottom: const TabBar(
              tabs: [
                Tab(text: "采集"),
                Tab(text: "巡检"),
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
        appBar: AppBar(title: const Text("报表")),
        body: const DataCollectionWidget(),
      );
    }
  }
}
