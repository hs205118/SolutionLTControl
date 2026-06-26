import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/scan_bluetooth_widget.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import 'raw_data_monitor_screen.dart';

class LiteCollectionPage extends StatelessWidget {
  final MultiCommManager multi;

  const LiteCollectionPage({super.key, required this.multi});

  @override
  Widget build(BuildContext context) {
    return RawDataMonitorScreen(
      onConnectDevice: () => _openConnectPage(context),
    );
  }

  Future<void> _openConnectPage(BuildContext context) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LiteCollectionConnectPage(multi: multi),
      ),
    );
  }
}

class _LiteCollectionConnectPage extends StatelessWidget {
  final MultiCommManager multi;

  const _LiteCollectionConnectPage({required this.multi});

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('lite_collection.connect_device')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(lang.translate('common.ok')),
          ),
        ],
      ),
      body: ScanBluetoothWidget(
        multi: multi,
        showConnectedDevices: true,
        managerUsage: CommManagerUsage.normalCollection,
        onConnected: (manager) async {
          final staleManagers = multi.managers
              .where((item) =>
                  item != manager &&
                  item.usage == CommManagerUsage.normalCollection &&
                  item.getDeviceId() == manager.getDeviceId() &&
                  item.status == CommStatus.disconnectedAfterConnected)
              .toList();
          for (final stale in staleManagers) {
            await multi.removeManager(stale);
          }
          if (context.mounted) Navigator.pop(context);
        },
      ),
    );
  }
}
