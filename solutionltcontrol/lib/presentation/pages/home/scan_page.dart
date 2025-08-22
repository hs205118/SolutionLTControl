import 'package:flutter/material.dart';
import '../../../services/communication/multi_comm_manager.dart';
import 'widgets/scan_bluetooth_widget.dart';
import 'widgets/scan_moc_widget.dart';
import 'widgets/scan_network_widget.dart';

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
      length: 3, // tab 数量
      child: Scaffold(
        body: Column(
          children: [
            // 顶部 TabBar
            Material(
              child: TabBar(
                tabs: const [
                  Tab(text: "蓝牙"),
                  Tab(text: "网络"),
                  Tab(text: "模拟"),
                ],
              ),
            ),

            // 占满剩余空间的 TabBarView
            Expanded(
              child: TabBarView(
                children: [
                  Center(child: ScanBluetoothWidget(multi: widget.multi)),
                  Center(child: ScanNetworkWidget(multi: widget.multi)),
                  Center(child: ScanMocWidget(multi: widget.multi)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
