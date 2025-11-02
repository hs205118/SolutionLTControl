import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../config/download_language_provider.dart';
import 'widgets/scan_bluetooth_widget.dart';
import 'widgets/scan_mock_widget.dart';
//import 'widgets/scan_network_widget.dart';

class ScanPage extends StatefulWidget {
  final MultiCommManager multi;

  const ScanPage({Key? key, required this.multi}) : super(key: key);

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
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
          title: Text(lang.translate('scanning_device')),
          bottom: TabBar(
            tabs: [
              Tab(text: lang.translate('bluetooth')),
              //Tab(text: "网络"),
              Tab(text: lang.translate('simulation')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ScanBluetoothWidget(multi: widget.multi),
            //ScanNetworkWidget(multi: widget.multi),
            ScanMockWidget(multi: widget.multi),
          ],
        ),
      ),
    );
  }
}
