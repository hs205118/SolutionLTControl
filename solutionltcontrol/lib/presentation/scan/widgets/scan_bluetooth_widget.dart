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

  // BLE 设备过滤器配置
  final BleDeviceFilter deviceFilter = const BleDeviceFilter();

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

      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 10),
        androidUsesFineLocation: true,
      );
      showMessage('开始扫描 BLE 设备...');

      scanSubscription = FlutterBluePlus.scanResults.listen(
        (results) {
          if (mounted) {
            setState(() {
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
    debugPrint("setConnected 被调用: ${mgr.getDeviceId()}");
    final idx = devices.indexWhere(
      (d) => d.remoteId.toString() == mgr.getDeviceId(),
    );
    final BluetoothDevice? device = idx != -1 ? devices[idx] : null;

    if (device != null && mounted) {
      setState(() {
        deviceStates[device.remoteId.toString()] =
            BluetoothConnectionState.connected;
      });
    }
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
    final hasGlobalOperation = super.hasActiveOperation;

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
                onPressed: hasGlobalOperation
                    ? null
                    : (isScanning ? stopScan : startScan),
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

    // 检查该设备是否在业务层的已连接列表中
    final isInConnectedList = connectedDevices.any(
      (mgr) => mgr.getDeviceId() == deviceId,
    );

    final isThisDeviceOperating = super.isOperationOwnedBy(deviceId);
    final hasOtherOperation =
        super.hasActiveOperation && !isThisDeviceOperating;

    // 只有当设备不在已连接列表中，且底层蓝牙状态是未连接时，才允许连接
    final canConnect =
        !isInConnectedList &&
        connectionState == BluetoothConnectionState.disconnected &&
        !super.hasActiveOperation;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Icon(
          Icons.bluetooth,
          color: isInConnectedList
              ? Colors
                    .green // 如果在业务层已连接列表中，显示绿色
              : getConnectionStateColor(connectionState),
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
                    color:
                        (isInConnectedList
                                ? Colors.green
                                : getConnectionStateColor(connectionState))
                            .withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isInConnectedList
                          ? Colors.green
                          : getConnectionStateColor(connectionState),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    isInConnectedList
                        ? '已连接'
                        : getConnectionStateText(connectionState),
                    style: TextStyle(
                      color: isInConnectedList
                          ? Colors.green
                          : getConnectionStateColor(connectionState),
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
        trailing: isThisDeviceOperating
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
                      onPressed: () => _cancelConnection(deviceId),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(40, 32),
                      ),
                      child: const Text('取消', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              )
            : isInConnectedList
            ? const Text(
                '已在列表',
                style: TextStyle(color: Colors.green, fontSize: 12),
              )
            : canConnect
            ? ElevatedButton(
                onPressed: () => _connectToDevice(device),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                child: const Text('连接', style: TextStyle(color: Colors.white)),
              )
            : hasOtherOperation
            ? const Text(
                '等待中',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              )
            : null,
      ),
    );
  }

  void _cancelConnection(String deviceId) {
    super.releaseOperationLock(deviceId);
    showMessage('已取消连接');
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    String deviceId = device.remoteId.toString();

    // 检查设备数量限制
    var deviceQuantity = AppConfig.instance.deviceQuantity;
    if (deviceQuantity > 0 && connectedDevices.length >= deviceQuantity) {
      showMessageBottom("已达到最大连接设备数量 ($deviceQuantity)，无法连接更多设备");
      return;
    }

    String deviceName = device.platformName.isNotEmpty
        ? device.platformName
        : "未知设备";

    // 使用父类的全局锁机制
    if (!acquireOperationLock(
      "正在连接 $deviceName",
      token: deviceId,
      timeout: const Duration(seconds: 30),
    )) {
      return;
    }

    GenericCommManager? newManager;

    try {
      newManager = GenericCommManager(
        type: DeviceType.bluetoothClient,
        deviceId: deviceId,
        config: {'deviceId': device.remoteId.toString()},
      );

      debugPrint("[_connectToDevice] 开始调用 addManager");
      bool success = await widget.multi.addManager(newManager);
      debugPrint("[_connectToDevice] addManager 返回: $success");

      if (success) {
        // 连接成功
        debugPrint("[_connectToDevice] 连接成功，刷新设备列表");
        if (mounted) {
          // 立即刷新已连接设备列表
          refreshConnectedDevices();
          // 短暂延迟后再次刷新，确保状态同步
          Future.delayed(const Duration(milliseconds: 100), () {
            if (mounted) {
              refreshConnectedDevices();
            }
          });
          showMessage('$deviceName 连接成功');
        }
      } else {
        // 连接失败 - addManager 返回 false，说明 manager 已被移除
        debugPrint("[_connectToDevice] 连接失败，manager 已被移除");
        if (mounted) {
          showMessage('连接失败：$deviceName');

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
                  const Text("• 设备超出蓝牙范围"),
                  const Text("• 设备电量不足或已关闭"),
                  const Text("• 设备正在被其他应用使用"),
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
      debugPrint('[_connectToDevice] 连接异常: $e');
      debugPrint('[_connectToDevice] StackTrace: $stackTrace');

      if (mounted) {
        showMessage('连接异常: $e');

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
      // 确保锁被释放
      if (mounted) {
        releaseOperationLock(deviceId);
        // 最后再刷新一次，确保 UI 状态正确
        refreshConnectedDevices();
      }
    }
  }
}
