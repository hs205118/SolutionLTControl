import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart'
    as fb_serial;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb_plus;

/// 统一蓝牙设备信息
class BluetoothClientInfomation {
  final String id; // Android: MAC地址; iOS/Win: UUID
  final String name; // 设备名称
  final bool bonded; // 是否已配对 (仅Android)

  BluetoothClientInfomation({
    required this.id,
    required this.name,
    this.bonded = false,
  });

  @override
  String toString() => '[$id] $name bonded=$bonded';
}

/// 获取当前平台可用的蓝牙设备列表
Future<List<BluetoothClientInfomation>> getBluetoothDevices() async {
  List<BluetoothClientInfomation> devices = [];

  try {
    if (Platform.isAndroid) {
      // Android: 获取已配对的经典蓝牙设备 (SPP)
      final bondedDevices = await fb_serial.FlutterBluetoothSerial.instance
          .getBondedDevices();
      for (var d in bondedDevices) {
        devices.add(
          BluetoothClientInfomation(
            id: d.address,
            name: d.name ?? '未知设备',
            bonded: true,
          ),
        );
      }

      // 同时扫描 BLE 设备
      await fb_plus.FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 4),
      );
      final scanResults = await fb_plus.FlutterBluePlus.scanResults.first;
      for (var r in scanResults) {
        devices.add(
          BluetoothClientInfomation(
            id: r.device.remoteId.str,
            name: r.device.platformName.isNotEmpty
                ? r.device.platformName
                : '未知BLE设备',
            bonded: false,
          ),
        );
      }
      await fb_plus.FlutterBluePlus.stopScan();
    } else if (Platform.isIOS ||
        Platform.isMacOS ||
        Platform.isWindows ||
        Platform.isLinux) {
      // iOS/Windows/macOS/Linux: 只能扫描 BLE
      await fb_plus.FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 4),
      );
      final scanResults = await fb_plus.FlutterBluePlus.scanResults.first;
      for (var r in scanResults) {
        devices.add(
          BluetoothClientInfomation(
            id: r.device.remoteId.str,
            name: r.device.platformName.isNotEmpty
                ? r.device.platformName
                : '未知BLE设备',
            bonded: false,
          ),
        );
      }
      await fb_plus.FlutterBluePlus.stopScan();
    } else if (Platform.operatingSystem == "harmonyos") {
      // 鸿蒙: 临时用 flutter_blue_plus 扫描 BLE
      await fb_plus.FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 4),
      );
      final scanResults = await fb_plus.FlutterBluePlus.scanResults.first;
      for (var r in scanResults) {
        devices.add(
          BluetoothClientInfomation(
            id: r.device.remoteId.str,
            name: r.device.platformName.isNotEmpty
                ? r.device.platformName
                : '未知BLE设备',
            bonded: false,
          ),
        );
      }
      await fb_plus.FlutterBluePlus.stopScan();
    } else {
      debugPrint("❌ 当前平台不支持蓝牙扫描: ${Platform.operatingSystem}");
    }
  } catch (e) {
    debugPrint("❌ 获取蓝牙设备失败: $e");
  }

  return devices;
}
