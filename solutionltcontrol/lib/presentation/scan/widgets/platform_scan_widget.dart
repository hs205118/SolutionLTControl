import 'dart:io';

import 'package:flutter/material.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import 'scan_bluetooth_widget.dart';
import 'scan_serial_widget.dart';

class PlatformScanWidget extends StatelessWidget {
  final MultiCommManager multi;
  final bool showConnectedDevices;
  final CommManagerUsage managerUsage;
  final ValueChanged<ICommManager>? onConnected;
  final String? windowsSerialDeviceId;

  const PlatformScanWidget({
    super.key,
    required this.multi,
    this.showConnectedDevices = true,
    this.managerUsage = CommManagerUsage.normalCollection,
    this.onConnected,
    this.windowsSerialDeviceId,
  });

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) {
      return ScanSerialWidget(
        multi: multi,
        showConnectedDevices: showConnectedDevices,
        managerUsage: managerUsage,
        onConnected: onConnected,
        windowsSerialDeviceId: windowsSerialDeviceId,
      );
    }
    return ScanBluetoothWidget(
      multi: multi,
      showConnectedDevices: showConnectedDevices,
      managerUsage: managerUsage,
      onConnected: onConnected,
    );
  }
}
