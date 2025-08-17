import 'dart:async';
import 'package:flutter_blue/flutter_blue.dart';
import 'base_communication_datasource.dart';

class BluetoothClientDataSource implements BaseCommunicationDataSource {
  FlutterBlue _flutterBlue = FlutterBlue.instance;
  BluetoothDevice? _device;
  BluetoothCharacteristic? _characteristic;
  final _controller = StreamController<List<int>>.broadcast();
  bool _connected = false;

  @override
  Stream<List<int>> get dataStream => _controller.stream;

  @override
  Future<bool> connect(Map<String, dynamic> config) async {
    final String deviceId = config['deviceId'] ?? '';
    final String serviceUuid = config['serviceUuid'] ?? '';
    final String characteristicUuid = config['characteristicUuid'] ?? '';

    if (deviceId.isEmpty || serviceUuid.isEmpty || characteristicUuid.isEmpty) {
      print('请提供 deviceId、serviceUuid 和 characteristicUuid');
      return false;
    }

    try {
      // 扫描设备直到找到指定 deviceId
      _flutterBlue.startScan(timeout: Duration(seconds: 5));
      _device = await _flutterBlue.scanResults
          .firstWhere(
            (results) => results.any((r) => r.device.id.id == deviceId),
          )
          .then(
            (results) =>
                results.firstWhere((r) => r.device.id.id == deviceId).device,
          );
      _flutterBlue.stopScan();

      // 连接设备
      await _device!.connect(autoConnect: false);
      _connected = true;

      // 获取服务和特征
      List<BluetoothService> services = await _device!.discoverServices();
      for (var service in services) {
        if (service.uuid.toString() == serviceUuid) {
          for (var char in service.characteristics) {
            if (char.uuid.toString() == characteristicUuid) {
              _characteristic = char;
              await _characteristic!.setNotifyValue(true);
              _characteristic!.value.listen((data) {
                print('收到蓝牙数据: $data');
                _controller.add(data);
              });
              print('蓝牙连接成功');
              return true;
            }
          }
        }
      }

      print('未找到指定服务或特征值');
      return false;
    } catch (e) {
      print('蓝牙连接失败: $e');
      return false;
    }
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    await _device?.disconnect();
    _device = null;
    _characteristic = null;
    await _controller.close();
  }

  @override
  bool get isConnected => _connected;

  @override
  Future<void> send(List<int> data) async {
    if (_characteristic != null && _connected) {
      await _characteristic!.write(data, withoutResponse: false);
    } else {
      print('未连接蓝牙，无法发送数据');
    }
  }
}
