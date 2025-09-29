import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/models/device_type.dart';
import 'scan_base_widget.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
import 'package:provider/provider.dart';

//import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
// 蓝牙设备扫描组件
class ScanBluetoothWidget extends ScanBaseWidget {
  const ScanBluetoothWidget({super.key, required super.multi});

  @override
  State<ScanBluetoothWidget> createState() => _ScanBluetoothWidgetState();
}

class _ScanBluetoothWidgetState
    extends ScanBaseWidgetState<ScanBluetoothWidget> {
  @override
  DeviceType get deviceType => DeviceType.bluetoothClient;

  List<BluetoothDevice> devices = [];
  List<ScanResult> scanResults = [];
  Map<String, BluetoothConnectionState> deviceStates = {};
  bool isScanning = false;
  bool bluetoothEnabled = false;
  StreamSubscription<List<ScanResult>>? scanSubscription;
  List<StreamSubscription<BluetoothConnectionState>>? connectionSubscriptions =
      [];
  BluetoothDevice? selectedDevice;
  bool _isConnecting = false;

  @override
  void initState() {
    super.initState();
    initBluetooth();
  }

  @override
  void dispose() {
    scanSubscription?.cancel();
    for (var subscription in connectionSubscriptions ?? []) {
      subscription.cancel();
    }
    super.dispose();
  }

  Future<void> initBluetooth() async {
    // 检查蓝牙状态
    await checkBluetoothState();

    // 监听蓝牙状态变化
    FlutterBluePlus.adapterState.listen((state) {
      if (mounted) {
        setState(() {
          bluetoothEnabled = state == BluetoothAdapterState.on;
        });
        if (!bluetoothEnabled) {
          stopScan();
        }
      }
    });

    // 获取已连接的设备
    getConnectedDevices();
  }

  Future<void> requestPermissions() async {
    if (Platform.isAndroid) {
      List<Permission> permissions = [];

      if (await Permission.bluetoothScan.isDenied) {
        permissions.add(Permission.bluetoothScan);
      }
      if (await Permission.bluetoothConnect.isDenied) {
        permissions.add(Permission.bluetoothConnect);
      }
      if (await Permission.bluetoothAdvertise.isDenied) {
        permissions.add(Permission.bluetoothAdvertise);
      }
      if (await Permission.location.isDenied) {
        permissions.add(Permission.location);
      }

      if (permissions.isNotEmpty) {
        Map<Permission, PermissionStatus> results = await permissions.request();

        bool hasRequiredPermissions = true;
        results.forEach((permission, status) {
          if (status != PermissionStatus.granted &&
              status != PermissionStatus.limited) {
            hasRequiredPermissions = false;
          }
        });

        if (!hasRequiredPermissions) {
          if (mounted) {
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('权限需求'),
                content: const Text('应用需要蓝牙相关权限才能正常工作，请在设置中手动开启权限'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('确定'),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      openAppSettings();
                    },
                    child: const Text('去设置'),
                  ),
                ],
              ),
            );
          }
        }
      }
    }
  }

  Future<void> checkBluetoothState() async {
    BluetoothAdapterState state = await FlutterBluePlus.adapterState.first;
    if (mounted) {
      setState(() {
        bluetoothEnabled = state == BluetoothAdapterState.on;
      });
    }
  }

  Future<void> getConnectedDevices() async {
    List<BluetoothDevice> connectedDevices =
        await FlutterBluePlus.connectedDevices;

    for (BluetoothDevice device in connectedDevices) {
      if (!devices.any((d) => d.remoteId == device.remoteId)) {
        devices.add(device);
        deviceStates[device.remoteId.toString()] =
            BluetoothConnectionState.connected;

        // 监听连接状态变化
        var subscription = device.connectionState.listen((state) {
          if (mounted) {
            setState(() {
              deviceStates[device.remoteId.toString()] = state;
            });
          }
        });
        connectionSubscriptions?.add(subscription);
      }
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> startScan() async {
    await requestPermissions();

    if (!bluetoothEnabled) {
      showMessage('请先开启蓝牙');
      return;
    }

    if (isScanning) return;

    setState(() {
      isScanning = true;
      scanResults.clear();
      selectedDevice = null;
    });

    try {
      bool isCurrentlyScanning = await FlutterBluePlus.isScanning.first;
      if (isCurrentlyScanning) {
        await FlutterBluePlus.stopScan();
      }

      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));

      scanSubscription = FlutterBluePlus.scanResults.listen(
        (results) {
          if (mounted) {
            setState(() {
              scanResults = results;
              updateDeviceList();
            });
          }
        },
        onError: (error) {
          print('扫描错误: $error');
          if (mounted) {
            showMessage('扫描出错: $error');
          }
        },
      );

      Timer(const Duration(seconds: 10), () {
        if (mounted) {
          stopScan();
        }
      });
    } catch (e) {
      print('扫描异常: $e');
      if (mounted) {
        showMessage('扫描失败: $e');
        setState(() {
          isScanning = false;
        });
      }
    }
  }

  void updateDeviceList() {
    for (ScanResult result in scanResults) {
      if (!devices.any((d) => d.remoteId == result.device.remoteId)) {
        devices.add(result.device);
        deviceStates[result.device.remoteId.toString()] =
            BluetoothConnectionState.disconnected;

        // 监听连接状态变化
        var subscription = result.device.connectionState.listen((state) {
          if (mounted) {
            setState(() {
              deviceStates[result.device.remoteId.toString()] = state;
            });
          }
        });
        connectionSubscriptions?.add(subscription);
      }
    }
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    scanSubscription?.cancel();
    if (mounted) {
      setState(() {
        isScanning = false;
      });
    }
  }

  String getConnectionStateText(BluetoothConnectionState state) {
    switch (state) {
      case BluetoothConnectionState.connected:
        return '已连接';
      case BluetoothConnectionState.connecting:
        return '连接中';
      case BluetoothConnectionState.disconnecting:
        return '断开中';
      case BluetoothConnectionState.disconnected:
      default:
        return '未连接';
    }
  }

  Color getConnectionStateColor(BluetoothConnectionState state) {
    switch (state) {
      case BluetoothConnectionState.connected:
        return Colors.green;
      case BluetoothConnectionState.connecting:
      case BluetoothConnectionState.disconnecting:
        return Colors.orange;
      case BluetoothConnectionState.disconnected:
      default:
        return Colors.grey;
    }
  }

  @override
  Widget buildScanningWidget(BuildContext context) {
    return Column(
      children: [
        // 蓝牙状态栏
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          color: bluetoothEnabled
              ? Colors.green.withOpacity(0.1)
              : Colors.red.withOpacity(0.1),
          child: Row(
            children: [
              Icon(
                bluetoothEnabled ? Icons.bluetooth : Icons.bluetooth_disabled,
                color: bluetoothEnabled ? Colors.green : Colors.red,
              ),
              const SizedBox(width: 8),
              Text(
                bluetoothEnabled ? '蓝牙已开启' : '蓝牙未开启',
                style: TextStyle(
                  color: bluetoothEnabled ? Colors.green : Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: isScanning ? stopScan : startScan,
                child: isScanning
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text('扫描中'),
                        ],
                      )
                    : const Text('开始扫描'),
              ),
            ],
          ),
        ),

        // 设备列表
        Expanded(
          child: devices.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.bluetooth_searching,
                        size: 64,
                        color: Colors.grey,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        '暂无发现设备',
                        style: TextStyle(fontSize: 18, color: Colors.grey),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isScanning ? '正在扫描中...' : '点击扫描按钮开始搜索',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: devices.length,
                  itemBuilder: (context, index) {
                    return buildDeviceCard(devices[index]);
                  },
                ),
        ),
      ],
    );
  }

  Widget buildDeviceCard(BluetoothDevice device) {
    String deviceId = device.remoteId.toString();
    BluetoothConnectionState connectionState =
        deviceStates[deviceId] ?? BluetoothConnectionState.disconnected;

    ScanResult? scanResult =
        scanResults
            .where((result) => result.device.remoteId == device.remoteId)
            .isNotEmpty
        ? scanResults.firstWhere(
            (result) => result.device.remoteId == device.remoteId,
          )
        : null;

    bool isSelected = selectedDevice?.remoteId == device.remoteId;
    bool canConnect =
        connectionState == BluetoothConnectionState.disconnected &&
        !_isConnecting;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: isSelected ? Colors.blue.withOpacity(0.1) : null,
      child: ListTile(
        leading: Icon(
          Icons.bluetooth,
          color: getConnectionStateColor(connectionState),
          size: 28,
        ),
        title: Text(
          device.platformName.isNotEmpty ? device.platformName : '未知设备',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('MAC: ${device.remoteId}'),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: getConnectionStateColor(
                      connectionState,
                    ).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: getConnectionStateColor(connectionState),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    getConnectionStateText(connectionState),
                    style: TextStyle(
                      color: getConnectionStateColor(connectionState),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (scanResult != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'RSSI: ${scanResult.rssi} dBm',
                      style: const TextStyle(color: Colors.blue, fontSize: 10),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canConnect && !isSelected)
              ElevatedButton(
                onPressed: () => _selectDevice(device),
                child: const Text('选择'),
              ),
            if (isSelected && canConnect)
              ElevatedButton(
                onPressed: _isConnecting
                    ? null
                    : () => _connectToDevice(device),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                child: _isConnecting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('连接', style: TextStyle(color: Colors.white)),
              ),
          ],
        ),
      ),
    );
  }

  void _selectDevice(BluetoothDevice device) {
    setState(() {
      selectedDevice = device;
    });
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    setState(() {
      _isConnecting = true;
    });

    try {
      showMessage(
        '正在连接到 ${device.platformName.isNotEmpty ? device.platformName : "未知设备"}...',
      );

      final newManager = GenericCommManager(
        type: DeviceType.bluetoothClient,
        config: {'deviceId': device.remoteId.toString()},
      );

      bool success = await widget.multi.addManager(newManager);

      if (success) {
        showMessage('连接成功');
        refreshConnectedDevices();
        setState(() {
          selectedDevice = null;
        });
      } else {
        showMessage('连接失败');
      }
    } catch (e) {
      showMessage('连接失败: $e');
    } finally {
      setState(() {
        _isConnecting = false;
      });
    }
  }
}
