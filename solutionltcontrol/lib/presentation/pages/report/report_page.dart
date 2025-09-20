import 'package:flutter/material.dart';

import 'widgets/report_data_collection_widget.dart';
import 'widgets/report_data_inspection_widget.dart';

import '../../../services/communication/multi_comm_manager.dart';
import '../home/widgets/scan_bluetooth_widget.dart';
import '../home/widgets/scan_mock_widget.dart';
import '../home/widgets/scan_network_widget.dart';

class ReportPage extends StatefulWidget {
  final MultiCommManager multi;

  const ReportPage({Key? key, required this.multi}) : super(key: key);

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
    return DefaultTabController(
      length: 3,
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
        body: TabBarView(
          children: [DataCollectionWidget(), DataInspectionWidget()],
        ),
      ),
    );
  }
}
