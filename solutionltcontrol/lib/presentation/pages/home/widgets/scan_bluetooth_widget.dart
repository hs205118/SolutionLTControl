import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/communication_type.dart';
import '../../../../services/communication/multi_comm_manager.dart';

class ScanBluetoothWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanBluetoothWidget({Key? key, required this.multi}) : super(key: key);

  @override
  State<ScanBluetoothWidget> createState() => _ScanBluetoothWidgetState();
}

class _ScanBluetoothWidgetState extends State<ScanBluetoothWidget> {
  int counter = 1;

  void _addNewManager() {
    final newManager = GenericCommManager(
      type: CommunicationType.mock,
      config: {'interval': 1000},
    );

    widget.multi.addManager(newManager);

    setState(() {
      counter++;
    });
  }

  List<BluetoothDevice> devices = [];
  List<ScanResult> scanResults = [];
  Map<String, BluetoothConnectionState> deviceStates = {};
  bool isScanning = false;
  bool bluetoothEnabled = false;
  StreamSubscription<List<ScanResult>>? scanSubscription;
  List<StreamSubscription<BluetoothConnectionState>>? connectionSubscriptions =
      [];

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
    // 检查权限
    await requestPermissions();

    // 检查蓝牙状态
    await checkBluetoothState();

    // 监听蓝牙状态变化
    FlutterBluePlus.adapterState.listen((state) {
      setState(() {
        bluetoothEnabled = state == BluetoothAdapterState.on;
      });
      if (!bluetoothEnabled) {
        stopScan();
      }
    });

    // 获取已连接的设备
    getConnectedDevices();
  }

  Future<void> requestPermissions() async {
    if (Platform.isAndroid) {
      // Android 12+ (API 31+) 需要新的蓝牙权限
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

      // 对于 Android 12 以下版本，仍需要位置权限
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
                title: Text('权限需求'),
                content: Text('应用需要蓝牙相关权限才能正常工作，请在设置中手动开启权限'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('确定'),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      openAppSettings();
                    },
                    child: Text('去设置'),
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
    setState(() {
      bluetoothEnabled = state == BluetoothAdapterState.on;
    });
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
          setState(() {
            deviceStates[device.remoteId.toString()] = state;
          });
        });
        connectionSubscriptions?.add(subscription);
      }
    }
    setState(() {});
  }

  Future<void> startScan() async {
    if (!bluetoothEnabled) {
      showSnackBar('请先开启蓝牙');
      return;
    }

    if (isScanning) return;

    setState(() {
      isScanning = true;
      scanResults.clear();
    });

    try {
      // 检查是否正在扫描
      bool isCurrentlyScanning = await FlutterBluePlus.isScanning.first;
      if (isCurrentlyScanning) {
        await FlutterBluePlus.stopScan();
      }

      // 开始扫描
      await FlutterBluePlus.startScan(timeout: Duration(seconds: 10));

      // 监听扫描结果
      scanSubscription = FlutterBluePlus.scanResults.listen(
        (results) {
          if (mounted) {
            setState(() {
              scanResults = results;
              // 更新设备列表
              updateDeviceList();
            });
          }
        },
        onError: (error) {
          print('扫描错误: $error');
          if (mounted) {
            showSnackBar('扫描出错: $error');
          }
        },
      );

      // 10秒后自动停止扫描
      Timer(Duration(seconds: 10), () {
        if (mounted) {
          stopScan();
        }
      });
    } catch (e) {
      print('扫描异常: $e');
      if (mounted) {
        showSnackBar('扫描失败: $e');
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
          setState(() {
            deviceStates[result.device.remoteId.toString()] = state;
          });
        });
        connectionSubscriptions?.add(subscription);
      }
    }
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    scanSubscription?.cancel();
    setState(() {
      isScanning = false;
    });
  }

  BluetoothCharacteristic? writeChar; // 保存全局的写 characteristic
  Future<void> connectToDevice(BluetoothDevice device) async {
    try {
      showSnackBar(
        '正在连接到 ${device.platformName.isNotEmpty ? device.platformName : "未知设备"}...',
      );

      await device.connect(timeout: Duration(seconds: 10));
      showSnackBar('连接成功');
      //await discoverWriteCharacteristic(device);

      // 🔍 发现服务
      List<BluetoothService> services = await device.discoverServices();

      for (var service in services) {
        print("Service UUID: ${service.uuid}");

        for (var characteristic in service.characteristics) {
          print("  Characteristic UUID: ${characteristic.uuid}");
          print("  Properties: ${characteristic.properties}");

          // ✅ 示例：订阅通知
          if (characteristic.properties.notify) {
            await characteristic.setNotifyValue(true);
            characteristic.lastValueStream.listen((value) {
              if (value.isEmpty) return;
              print("收到数据: $value"); // 这是字节数组
              String str = String.fromCharCodes(value);
              showSnackBar("收到数据: $value");
              print("转为字符串: $str");
            });
          }
          writeChar = characteristic;
          // ✅ 示例：发送数据（写 characteristic）
          if (characteristic.properties.write) {
            //await characteristic.write(
            //  [0x01, 0x02, 0x03], // 要发送的字节
            //value,
            // withoutResponse: false,
            // );
            //print("已发送数据 [0x01,0x02,0x03]");
          }
        }
      }
    } catch (e) {
      showSnackBar('连接失败: $e');
    }
  }

  Future<void> disconnectDevice(BluetoothDevice device) async {
    try {
      await device.disconnect();
      showSnackBar('已断开连接');
    } catch (e) {
      showSnackBar('断开连接失败: $e');
    }
  }

  void showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: Duration(seconds: 2)),
    );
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

  Future<void> discoverWriteCharacteristic(BluetoothDevice device) async {
    List<BluetoothService> services = await device.discoverServices();
    for (var service in services) {
      for (var characteristic in service.characteristics) {
        if (characteristic.properties.write ||
            characteristic.properties.writeWithoutResponse) {
          writeChar = characteristic;
          print("找到可写的特征值: ${characteristic.uuid}");
          return;
        }
      }
    }
    print("未找到可写的特征值");
  }

  Future<void> sendData(List<int> data) async {
    if (writeChar == null) {
      showSnackBar("未找到写特征值，请先连接设备");
      return;
    }
    try {
      // 有的设备要 withResponse，有的要 withoutResponse，二选一
      await writeChar!.write(data, withoutResponse: false);
      showSnackBar("已发送数据: $data");
    } catch (e) {
      showSnackBar("发送失败: $e");
    }
  }

  Widget buildDeviceCard(BluetoothDevice device) {
    String deviceId = device.remoteId.toString();
    BluetoothConnectionState connectionState =
        deviceStates[deviceId] ?? BluetoothConnectionState.disconnected;

    // 获取设备的扫描结果信息
    ScanResult? scanResult =
        scanResults
            .where((result) => result.device.remoteId == device.remoteId)
            .isNotEmpty
        ? scanResults.firstWhere(
            (result) => result.device.remoteId == device.remoteId,
          )
        : null;

    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: () async {
                    // 🔧 调用发送方法
                    await sendData([0x01, 0x02, 0x03]);
                  },
                  child: Icon(
                    Icons.bluetooth,
                    color: getConnectionStateColor(connectionState),
                    size: 28,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.platformName.isNotEmpty
                            ? device.platformName
                            : '未知设备',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'MAC: ${device.remoteId}',
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: getConnectionStateColor(
                      connectionState,
                    ).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: getConnectionStateColor(connectionState),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    getConnectionStateText(connectionState),
                    style: TextStyle(
                      color: getConnectionStateColor(connectionState),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (scanResult != null) ...[
                  SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'RSSI: ${scanResult.rssi} dBm',
                      style: TextStyle(color: Colors.blue, fontSize: 10),
                    ),
                  ),
                ],
                Spacer(),
                ElevatedButton(
                  onPressed:
                      connectionState == BluetoothConnectionState.connecting ||
                          connectionState ==
                              BluetoothConnectionState.disconnecting
                      ? null
                      : () {
                          if (connectionState ==
                              BluetoothConnectionState.connected) {
                            disconnectDevice(device);
                          } else {
                            connectToDevice(device);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        connectionState == BluetoothConnectionState.connected
                        ? Colors.red
                        : Colors.blue,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  child: Text(
                    connectionState == BluetoothConnectionState.connected
                        ? '断开'
                        : connectionState == BluetoothConnectionState.connecting
                        ? '连接中...'
                        : connectionState ==
                              BluetoothConnectionState.disconnecting
                        ? '断开中...'
                        : '连接',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('蓝牙设备管理'),
        actions: [
          IconButton(
            icon: Icon(isScanning ? Icons.stop : Icons.refresh),
            onPressed: isScanning ? stopScan : startScan,
          ),
        ],
      ),
      body: Column(
        children: [
          // 状态栏
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(16),
            color: bluetoothEnabled
                ? Colors.green.withOpacity(0.1)
                : Colors.red.withOpacity(0.1),
            child: Row(
              children: [
                Icon(
                  bluetoothEnabled ? Icons.bluetooth : Icons.bluetooth_disabled,
                  color: bluetoothEnabled ? Colors.green : Colors.red,
                ),
                SizedBox(width: 8),
                Text(
                  bluetoothEnabled ? '蓝牙已开启' : '蓝牙未开启',
                  style: TextStyle(
                    color: bluetoothEnabled ? Colors.green : Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Spacer(),
                if (isScanning) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
                    ),
                  ),
                  SizedBox(width: 8),
                  Text('扫描中...'),
                ],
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
                        Icon(
                          Icons.bluetooth_searching,
                          size: 64,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Text(
                          '暂无发现设备',
                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        ),
                        SizedBox(height: 8),
                        Text(
                          '点击右上角刷新按钮开始扫描',
                          style: TextStyle(fontSize: 14, color: Colors.grey),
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
      ),
      /*
      floatingActionButton: FloatingActionButton(
        onPressed: isScanning ? stopScan : startScan,
        backgroundColor: Colors.blue,
        child: Icon(
          isScanning ? Icons.stop : Icons.search,
          color: Colors.white,
        ),
      ),
      */
    );
  }
}
