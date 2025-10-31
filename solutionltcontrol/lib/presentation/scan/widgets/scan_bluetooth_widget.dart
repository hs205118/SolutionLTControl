// 蓝牙设备扫描组件
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../data/datasources/communication/i_comm_manager.dart';
import '../../../../data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../config/app_config.dart';
import 'ble_device_filter.dart';
import 'scan_base_widget.dart';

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

  // 全局连接状态控制
  String? _currentConnectingDeviceId;
  Timer? _connectionTimeoutTimer;

  // BLE 设备过滤器配置
  // TODO: 根据实际需求修改过滤条件
  final BleDeviceFilter deviceFilter = const BleDeviceFilter(
    // 示例：只显示名称以 "MyDevice" 开头的设备
    // namePrefix: ['MyDevice', 'BLE_'],

    // 示例：只显示名称包含特定关键词的设备
    // nameContains: ['Sensor', 'Light'],

    // 示例：只显示包含特定服务 UUID 的设备
    // serviceUuids: ['0000180a-0000-1000-8000-00805f9b34fb'],

    // 示例：只显示信号强度大于 -80 的设备
    // minRssi: -80,
  );

  @override
  void initState() {
    super.initState();
    initBluetooth();
  }

  @override
  void dispose() {
    scanSubscription?.cancel();
    _connectionTimeoutTimer?.cancel();
    for (var subscription in connectionSubscriptions ?? []) {
      subscription.cancel();
    }
    super.dispose();
  }

  Future<void> initBluetooth() async {
    try {
      if (Platform.isWindows) {
        debugPrint("initBluetooth windows 未运行");
        return;
      }
      await checkBluetoothState();

      FlutterBluePlus.adapterState.listen((state) {
        if (mounted) {
          setState(() {
            bluetoothEnabled = state == BluetoothAdapterState.on;
          });
          if (!bluetoothEnabled) {
            stopScan();
            showMessage("蓝牙已关闭");
          }
        }
      });

      await getConnectedDevices();
    } catch (e) {
      print('[_ScanBluetoothWidgetState] Error in initBluetooth: $e');
      showMessage("蓝牙初始化失败: $e");
    }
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
                    child: const Text('取消'),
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
    try {
      BluetoothAdapterState state = await FlutterBluePlus.adapterState.first;
      if (mounted) {
        setState(() {
          bluetoothEnabled = state == BluetoothAdapterState.on;
        });
      }
    } catch (e) {
      print('[_ScanBluetoothWidgetState] Error checking bluetooth state: $e');
    }
  }

  Future<void> getConnectedDevices() async {
    try {
      List<BluetoothDevice> connectedDevices = FlutterBluePlus.connectedDevices;

      for (BluetoothDevice device in connectedDevices) {
        if (!devices.any((d) => d.remoteId == device.remoteId)) {
          devices.add(device);

          debugPrint("设备连接了");

          deviceStates[device.remoteId.toString()] =
              BluetoothConnectionState.connected;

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
    } catch (e) {
      print('[_ScanBluetoothWidgetState] Error getting connected devices: $e');
    }
  }

  Future<void> startScan() async {
    await requestPermissions();

    if (!bluetoothEnabled) {
      showMessage('请先开启蓝牙');
      return;
    }

    if (isScanning) {
      showMessage('正在扫描中...');
      return;
    }

    setState(() {
      isScanning = true;
      scanResults.clear();
      devices.clear();
    });

    try {
      bool isCurrentlyScanning = await FlutterBluePlus.isScanning.first;
      if (isCurrentlyScanning) {
        await FlutterBluePlus.stopScan();
      }

      // 只扫描 BLE 设备，不扫描经典蓝牙
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 10),
        androidUsesFineLocation: true,
      );
      showMessage('开始扫描 BLE 设备...');

      scanSubscription = FlutterBluePlus.scanResults.listen(
        (results) {
          if (mounted) {
            setState(() {
              // 过滤出符合条件的 BLE 设备
              scanResults = results.where((result) {
                return deviceFilter.matches(result);
              }).toList();
              updateDeviceList();
            });
          }
        },
        onError: (error) {
          print('[_ScanBluetoothWidgetState] 扫描错误: $error');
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
      print('[_ScanBluetoothWidgetState] 扫描异常: $e');
      if (mounted) {
        showMessage('扫描失败: $e');
        setState(() {
          isScanning = false;
        });
      }
    }
  }

  @override
  void setConnected(ICommManager mgr) {
    debugPrint("设置设备连接成功");
    // 安全查找 device（避免 first 抛异常）
    final idx = devices.indexWhere(
      (d) => d.remoteId.toString() == mgr.getDeviceId(),
    );
    final BluetoothDevice? device = idx != -1 ? devices[idx] : null;

    if (device != null) {
      // 如果需要额外监听底层 connectionState，可以在这里订阅并更新 deviceStates
      //（注意：避免重复订阅 — 若已有订阅逻辑，应复用或先取消旧订阅）
      device.connectionState.listen((state) {
        if (mounted) {
          setState(() {
            deviceStates[device.remoteId.toString()] = state;
          });
        }
      });
    }

    // 保留原本通过 mgr 更新 UI 状态的行为（前提：mgr.getDeviceId() 与 device.remoteId.toString() 格式一致）
    //deviceStates[mgr.getDeviceId()] = BluetoothConnectionState.connected;
  }

  void updateDeviceList() {
    for (ScanResult result in scanResults) {
      if (!devices.any((d) => d.remoteId == result.device.remoteId)) {
        devices.add(result.device);
        deviceStates[result.device.remoteId.toString()] =
            BluetoothConnectionState.disconnected;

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
    try {
      await FlutterBluePlus.stopScan();
      scanSubscription?.cancel();
      if (mounted) {
        setState(() {
          isScanning = false;
        });
        if (devices.isNotEmpty) {
          showMessage('扫描完成，发现 ${devices.length} 个设备');
        } else {
          showMessage('扫描完成，未发现符合条件的设备');
        }
      }
    } catch (e) {
      print('[_ScanBluetoothWidgetState] Error stopping scan: $e');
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
  Future<bool> _checkDeviceAvailability(ICommManager device) async {
    try {
      return bluetoothEnabled;
    } catch (e) {
      print('[_ScanBluetoothWidgetState] Device availability check failed: $e');
      return false;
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

        // 全局连接提示
        if (_currentConnectingDeviceId != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: Colors.orange.withOpacity(0.1),
            child: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    '正在连接设备，请等待连接完成后再连接其他设备',
                    style: TextStyle(color: Colors.orange),
                  ),
                ),
                TextButton(
                  onPressed: _cancelConnection,
                  child: const Text('取消'),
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

    bool isThisDeviceConnecting = _currentConnectingDeviceId == deviceId;
    bool hasOtherDeviceConnecting =
        _currentConnectingDeviceId != null &&
        _currentConnectingDeviceId != deviceId;
    bool canConnect =
        connectionState == BluetoothConnectionState.disconnected &&
        _currentConnectingDeviceId == null;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
        trailing: isThisDeviceConnecting
            ? SizedBox(
                width: 80,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: _cancelConnection,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(40, 32),
                      ),
                      child: const Text('取消', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              )
            : canConnect
            ? ElevatedButton(
                onPressed: () => _connectToDevice(device),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                child: const Text('连接', style: TextStyle(color: Colors.white)),
              )
            : hasOtherDeviceConnecting
            ? const Text(
                '等待中',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              )
            : null,
      ),
    );
  }

  // 取消连接
  void _cancelConnection() {
    if (_currentConnectingDeviceId != null) {
      showMessage('已取消连接');
      _connectionTimeoutTimer?.cancel();
      setState(() {
        _currentConnectingDeviceId = null;
      });
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    String deviceId = device.remoteId.toString();

    // 检查是否有其他设备正在连接
    if (_currentConnectingDeviceId != null) {
      showMessage('有其他设备正在连接中，请稍后再试');
      return;
    }

    var deviceQuantity = AppConfig.instance.deviceQuantity;
    if (deviceQuantity > 0 && connectedDevices.length >= deviceQuantity) {
      showMessageBottom("已达到最大连接设备数量 ($deviceQuantity)，无法连接更多设备");
      return;
    }

    setState(() {
      _currentConnectingDeviceId = deviceId;
    });

    // 设置连接超时（30秒）
    _connectionTimeoutTimer = Timer(const Duration(seconds: 30), () {
      if (_currentConnectingDeviceId == deviceId) {
        showMessage('连接超时，请重试');
        setState(() {
          _currentConnectingDeviceId = null;
        });
      }
    });

    try {
      String deviceName = device.platformName.isNotEmpty
          ? device.platformName
          : "未知设备";
      showMessage('正在连接到 $deviceName...');

      final newManager = GenericCommManager(
        type: DeviceType.bluetoothClient,
        deviceId: deviceId,
        config: {'deviceId': device.remoteId.toString()},
      );

      bool success = await widget.multi.addManager(newManager);

      // 检查是否被取消
      if (_currentConnectingDeviceId != deviceId) {
        showMessage('连接已取消');
        return;
      }

      if (success) {
        debugPrint("连接成功了但是不修改状态一直等到UI丢出消息");
      } else {
        showMessage('连接失败：设备可能已存在或无法连接');

        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.warning, color: Colors.orange),
                  SizedBox(width: 8),
                  Text("连接失败"),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("无法连接到蓝牙设备。可能的原因："),
                  const SizedBox(height: 8),
                  const Text("• 该设备已经连接"),
                  const Text("• 设备超出蓝牙范围"),
                  const Text("• 设备电量不足或已关闭"),
                  const Text("• 蓝牙连接数量已达上限"),
                  const SizedBox(height: 12),
                  Text(
                    "设备: $deviceName\nMAC: ${device.remoteId}",
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("确定"),
                ),
              ],
            ),
          );
        }
      }
    } catch (e, stackTrace) {
      // 检查是否被取消
      if (_currentConnectingDeviceId != deviceId) {
        showMessage('连接已取消');
        return;
      }

      print('[_ScanBluetoothWidgetState] Error connecting to device: $e');
      print('[_ScanBluetoothWidgetState] StackTrace: $stackTrace');
      showMessage('连接失败: $e');

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.error_outline, color: Colors.red),
                SizedBox(width: 8),
                Text("连接错误"),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("连接过程中发生错误："),
                const SizedBox(height: 8),
                Text(
                  '$e',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text("确定"),
              ),
            ],
          ),
        );
      }
    } finally {
      _connectionTimeoutTimer?.cancel();
      if (mounted && _currentConnectingDeviceId == deviceId) {
        setState(() {
          _currentConnectingDeviceId = null;
        });
      }
    }
  }
}
