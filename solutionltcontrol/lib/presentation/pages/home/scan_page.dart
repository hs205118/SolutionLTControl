import 'package:flutter/material.dart';
import '../../../services/communication/multi_comm_manager.dart';
import 'widgets/scan_bluetooth_widget.dart';
import 'widgets/scan_mock_widget.dart';
import 'widgets/scan_network_widget.dart';
import '../../../data/repositories/settings_config.dart';

class ScanPage extends StatefulWidget {
  final MultiCommManager multi;
  final SettingsConfig? settingsConfig;

  const ScanPage({
    Key? key,
    required this.multi,
    required SettingsConfig? this.settingsConfig,
  }) : super(key: key);

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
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
          title: const Text("扫描设备"),
          bottom: const TabBar(
            tabs: [
              Tab(text: "蓝牙"),
              Tab(text: "网络"),
              Tab(text: "模拟"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ScanBluetoothWidget(multi: widget.multi),
            ScanNetworkWidget(multi: widget.multi),
            ScanMockWidget(
              multi: widget.multi,
              settingsConfig: widget.settingsConfig,
            ),
          ],
        ),
      ),
    );
  }
}
