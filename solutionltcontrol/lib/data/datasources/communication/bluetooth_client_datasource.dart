import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'base_communication_datasource.dart';

/// Android 使用 flutter_bluetooth_serial
/// Windows/iOS/其他使用 flutter_blue_plus
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart'
    as fb_serial;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb_plus;

/// 通用蓝牙客户端数据源
class BluetoothClientDataSource implements BaseCommunicationDataSource {
  fb_serial.BluetoothConnection? _serialConnection; // for Android SPP
  fb_plus.BluetoothDevice? _bleDevice; // for BLE (Win/iOS)
  StreamSubscription<List<int>>? _bleSub;

  final _controller = StreamController<List<int>>.broadcast();
  bool _connected = false;

  @override
  Stream<List<int>> get dataStream => _controller.stream;

  @override
  Future<bool> connect(Map<String, dynamic> config) async {
    final String deviceId = config['deviceId'] ?? ''; // MAC 或 UUID

    if (deviceId.isEmpty) {
      debugPrint('❌ 请提供蓝牙设备的标识 deviceId');
      return false;
    }

    try {
      if (Platform.isAndroid) {
        // Android: RFCOMM SPP
        _serialConnection = await fb_serial.BluetoothConnection.toAddress(
          deviceId,
        );
        _connected = true;
        debugPrint('✅ 已连接到 Android 蓝牙设备 $deviceId');

        _serialConnection!.input
            ?.listen((data) {
              debugPrint('📥 [Android] 收到数据: $data');
              _controller.add(data);
            })
            .onDone(() => disconnect());

        return true;
      } else if (Platform.isWindows || Platform.isIOS || Platform.isMacOS) {
        // Windows/iOS/macOS: 使用 BLE
        _bleDevice = fb_plus.BluetoothDevice.fromId(deviceId);
        await _bleDevice!.connect();
        _connected = true;
        debugPrint('✅ 已连接到 BLE 设备 $deviceId');

        // 监听服务与特征
        List<fb_plus.BluetoothService> services = await _bleDevice!
            .discoverServices();
        for (var service in services) {
          for (var c in service.characteristics) {
            if (c.properties.notify) {
              await c.setNotifyValue(true);
              _bleSub = c.lastValueStream.listen((data) {
                debugPrint('📥 [BLE] 收到数据: $data');
                _controller.add(data);
              });
            }
          }
        }

        return true;
      } else {
        debugPrint('❌ 当前平台不支持蓝牙连接: ${Platform.operatingSystem}');
        return false;
      }
    } catch (e) {
      debugPrint('蓝牙连接失败: $e');
      return false;
    }
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    if (Platform.isAndroid) {
      await _serialConnection?.close();
      _serialConnection = null;
    } else {
      await _bleSub?.cancel();
      if (_bleDevice != null) {
        await _bleDevice!.disconnect();
      }
      _bleDevice = null;
    }
    debugPrint('🔌 蓝牙连接已断开');
  }

  @override
  bool get isConnected => _connected;

  @override
  Future<void> send(List<int> data) async {
    if (!_connected) {
      debugPrint('❌ 未连接蓝牙，无法发送数据');
      return;
    }

    if (Platform.isAndroid) {
      // Android SPP
      print("注释了发送数据 蓝牙");
      //_serialConnection?.output.add(data);
      await _serialConnection?.output.allSent;
    } else {
      // BLE (需要找到写特征)
      if (_bleDevice != null) {
        List<fb_plus.BluetoothService> services = await _bleDevice!
            .discoverServices();
        for (var service in services) {
          for (var c in service.characteristics) {
            if (c.properties.write) {
              await c.write(data, withoutResponse: false);
              return;
            }
          }
        }
      }
    }
  }
}
