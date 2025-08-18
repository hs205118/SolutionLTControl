import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb_plus;

/// 可统一展示的蓝牙设备信息
class BluetoothDeviceInfo {
  final String id; // Android: MAC 地址; Windows/iOS 等: UUID
  final String name;
  final bool bonded; // 仅 Android 经典蓝牙可以标记已配对

  BluetoothDeviceInfo({
    required this.id,
    required this.name,
    this.bonded = false,
  });
  @override
  String toString() => '[$id] $name (bonded=$bonded)';
}

/// 跨平台获取蓝牙设备列表
Future<List<BluetoothDeviceInfo>> getBluetoothDevices() async {
  List<BluetoothDeviceInfo> devices = [];

  try {
    if (true || Platform.isWindows) {
      // Windows 平台必须使用 flutter_blue_plus_windows
      await fb_plus.FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 4),
      );
      final scanResults = await fb_plus.FlutterBluePlus.scanResults.first;
      for (var r in scanResults) {
        devices.add(
          BluetoothDeviceInfo(
            id: r.device.remoteId.str,
            name: r.device.platformName.isNotEmpty
                ? r.device.platformName
                : '未知 BLE 设备',
          ),
        );
      }
      await fb_plus.FlutterBluePlus.stopScan();
    } else if (Platform.isIOS || Platform.isMacOS || Platform.isLinux) {
      // 这些平台统一使用 flutter_blue_plus BLE 扫描
      await fb_plus.FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 4),
      );
      final scanResults = await fb_plus.FlutterBluePlus.scanResults.first;
      for (var r in scanResults) {
        devices.add(
          BluetoothDeviceInfo(
            id: r.device.remoteId.str,
            name: r.device.platformName.isNotEmpty
                ? r.device.platformName
                : '未知 BLE 设备',
          ),
        );
      }
      await fb_plus.FlutterBluePlus.stopScan();
    } else {
      debugPrint('当前平台不支持蓝牙扫描: ${Platform.operatingSystem}');
    }
  } catch (e) {
    debugPrint('获取蓝牙设备失败: $e');
  }

  return devices;
}
