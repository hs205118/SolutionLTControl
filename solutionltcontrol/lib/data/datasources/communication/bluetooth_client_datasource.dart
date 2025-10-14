import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'base_communication_datasource.dart';

/// Android 使用 flutter_bluetooth_serial
/// Windows/iOS/其他使用 flutter_blue_plus
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb_plus;

/// 通用蓝牙客户端数据源
class BluetoothClientDataSource extends BaseCommunicationDataSource {
  fb_plus.BluetoothDevice? _bleDevice; // for BLE (Win/iOS)
  StreamSubscription<List<int>>? _bleSub;

  final _controller = StreamController<List<int>>.broadcast();
  bool _connected = false;

  // 监听底层设备连接状态
  StreamSubscription<fb_plus.BluetoothConnectionState>? _stateSub;

  @override
  Stream<List<int>> get dataStream => _controller.stream;

  @override
  Future<bool> connectSub(Map<String, dynamic> config) async {
    final String deviceId = config['deviceId'] ?? ''; // MAC 或 UUID

    if (deviceId.isEmpty) {
      debugPrint('❌ 请提供蓝牙设备的标识 deviceId');
      return false;
    }

    try {
      if (Platform.isAndroid ||
          Platform.isWindows ||
          Platform.isIOS ||
          Platform.isMacOS) {
        // Windows/iOS/macOS: 使用 BLE
        _bleDevice = fb_plus.BluetoothDevice.fromId(deviceId);
        await _bleDevice!.connect();
        _connected = true;
        debugPrint('✅ 已连接到 BLE 设备 $deviceId');

        // 订阅底层连接状态变化，若被动断开则发出断开通知
        _stateSub?.cancel();
        _stateSub = _bleDevice!.state.listen(
          (fb_plus.BluetoothConnectionState s) {
            debugPrint('📶 BLE state changed: $s for $deviceId');
            if (s == fb_plus.BluetoothConnectionState.disconnected) {
              if (_connected) {
                _connected = false;
                // 取消特征通知订阅
                _bleSub?.cancel();
                _bleSub = null;
                debugPrint('🔌 被动检测到设备断开: $deviceId');
                connectionController.add(
                  ConnectionEvent(
                    false,
                    reason: 'remote_disconnected',
                    disconnectByRemote: true,
                  ),
                );
              }
            } else if (s == fb_plus.BluetoothDeviceState.connected) {
              if (!_connected) {
                _connected = true;
                connectionController.add(ConnectionEvent(true));
              }
            }
          },
          onError: (e) {
            debugPrint('⚠️ 监听 BLE 状态出错: $e');
          },
        );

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
  Future<void> disconnectSub() async {
    _connected = false;
    await _bleSub?.cancel();
    await _stateSub?.cancel();
    if (_bleDevice != null) {
      await _bleDevice!.disconnect();
      _bleDevice = null;
    }
    debugPrint('🔌 蓝牙连接已断开');
  }

  @override
  bool get isConnected => _connected;

  @override
  String getDeviceName() {
    return "xxxx";
  }

  @override
  int getDeviceCode() {
    return 0;
  }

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
      //await _serialConnection?.output.allSent;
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

  // 可选：当类不再使用时关闭 controller（若有生命周期管理处调用）
  @override
  void dispose() {
    _bleSub?.cancel();
    _stateSub?.cancel();
    _controller.close();
    try {
      super.dispose();
    } catch (_) {}
  }
}
