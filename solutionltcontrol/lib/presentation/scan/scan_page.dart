import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../config/download_language_provider.dart';
import '../../config/user_config_provider.dart';
import 'widgets/scan_bluetooth_widget.dart';
import 'widgets/scan_mock_widget.dart';
//import 'widgets/scan_network_widget.dart';

class ScanPage extends StatefulWidget {
  final MultiCommManager multi;

  const ScanPage({super.key, required this.multi});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;
  bool _lastEnableMockDevice = false;

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  void _updateTabController(bool enableMockDevice) {
    if (_lastEnableMockDevice != enableMockDevice) {
      _tabController?.dispose();
      _tabController =
          TabController(length: enableMockDevice ? 2 : 1, vsync: this);
      _lastEnableMockDevice = enableMockDevice;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();

    return Consumer<UserConfigProvider>(
      builder: (context, userConfig, child) {
        final enableMockDevice = userConfig.getEnableMockDeviceSync();
        _updateTabController(enableMockDevice);

        return Scaffold(
          appBar: AppBar(
            title: Text(lang.translate('scanning_device')),
            bottom: enableMockDevice
                ? TabBar(
                    controller: _tabController,
                    tabs: [
                      Tab(text: lang.translate('bluetooth')),
                      Tab(text: lang.translate('simulation')),
                    ],
                  )
                : null,
          ),
          body: enableMockDevice
              ? TabBarView(
                  controller: _tabController,
                  children: [
                    ScanBluetoothWidget(multi: widget.multi),
                    ScanMockWidget(multi: widget.multi),
                  ],
                )
              : ScanBluetoothWidget(multi: widget.multi),
        );
      },
    );
  }
}
