import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

// 定义蓝牙服务需要暴露的数据模型
class BluetoothScanResult {
  final BluetoothDevice device;
  final int rssi;
  BluetoothScanResult(this.device, this.rssi);
}

// 蓝牙服务的抽象接口
abstract class BluetoothHelper {
  // 蓝牙适配器状态流
  Stream<BluetoothAdapterState> get adapterState;

  // 扫描结果流
  Stream<List<BluetoothScanResult>> get scanResults;

  // 是否正在扫描的状态流
  Stream<bool> get isScanning;

  // 初始化服务
  Future<void> initialize();

  // 开始扫描
  Future<void> startScan({Duration timeout});

  // 停止扫描
  Future<void> stopScan();

  // 获取已连接的设备
  List<BluetoothDevice> getConnectedDevices();

  // 清理资源
  void dispose();
}
