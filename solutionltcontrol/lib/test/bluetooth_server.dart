import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class MyAppBluetoothServer extends StatelessWidget {
  const MyAppBluetoothServer({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '简化 BLE 服务端',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
        ),
      ),
      home: SimpleBLEServerScreen(),
    );
  }
}

class SimpleBLEServerScreen extends StatefulWidget {
  const SimpleBLEServerScreen({super.key});

  @override
  _SimpleBLEServerScreenState createState() => _SimpleBLEServerScreenState();
}

class _SimpleBLEServerScreenState extends State<SimpleBLEServerScreen> {
  // 模拟的服务配置
  static const String SERVICE_UUID = "12345678-1234-1234-1234-123456789abc";

  bool isServerRunning = false;
  bool bluetoothEnabled = false;
  String deviceName = "Flutter-BLE-Server";
  List<String> serverLogs = [];
  List<String> connectedClients = [];

  // 服务端数据
  Map<String, dynamic> serverData = {
    'deviceId': 'FBS-001',
    'deviceName': 'Flutter BLE Server',
    'temperature': 25.6,
    'humidity': 60.2,
    'battery': 85,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
    'status': 'active',
    'version': '1.0.0',
  };

  Timer? dataUpdateTimer;
  Timer? heartbeatTimer;

  @override
  void initState() {
    super.initState();
    initializeServer();
  }

  @override
  void dispose() {
    dataUpdateTimer?.cancel();
    heartbeatTimer?.cancel();
    stopServer();
    super.dispose();
  }

  Future<void> initializeServer() async {
    await requestPermissions();
    await checkBluetoothState();

    // 监听蓝牙状态变化
    FlutterBluePlus.adapterState.listen((state) {
      setState(() {
        bluetoothEnabled = state == BluetoothAdapterState.on;
      });
      if (!bluetoothEnabled && isServerRunning) {
        stopServer();
      }
    });
  }

  Future<void> requestPermissions() async {
    List<Permission> permissions = [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.bluetoothAdvertise,
      Permission.location,
    ];

    Map<Permission, PermissionStatus> results = await permissions.request();

    bool hasAllPermissions = results.values.every(
      (status) =>
          status == PermissionStatus.granted ||
          status == PermissionStatus.limited,
    );

    if (!hasAllPermissions) {
      addLog('警告: 某些权限未获得，功能可能受限');

      // 显示权限说明对话框
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('权限说明'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('BLE 服务端需要以下权限：'),
                SizedBox(height: 8),
                _buildPermissionItem('🔵 蓝牙权限', '用于蓝牙通信'),
                _buildPermissionItem('📡 蓝牙广播权限', '用于作为 BLE 外设'),
                _buildPermissionItem('📍 位置权限', '用于蓝牙设备扫描'),
                SizedBox(height: 12),
                Text(
                  '请在系统设置中手动开启这些权限以获得最佳体验。',
                  style: TextStyle(color: Colors.orange[700], fontSize: 13),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('稍后设置'),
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
    } else {
      addLog('所有必需权限已获得');
    }
  }

  Widget _buildPermissionItem(String title, String description) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          Text(
            description,
            style: TextStyle(color: Colors.grey[600], fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> checkBluetoothState() async {
    BluetoothAdapterState state = await FlutterBluePlus.adapterState.first;
    setState(() {
      bluetoothEnabled = state == BluetoothAdapterState.on;
    });
  }

  Future<void> startServer() async {
    if (!bluetoothEnabled) {
      showSnackBar('请先开启蓝牙');
      return;
    }

    try {
      addLog('正在启动 BLE 服务端...');

      setState(() {
        isServerRunning = true;
      });

      // 更新设备数据
      updateServerData();

      // 启动数据更新定时器
      startDataUpdateTimer();

      // 启动心跳定时器
      startHeartbeatTimer();

      // 模拟服务启动过程
      await Future.delayed(Duration(seconds: 1));

      addLog('✅ BLE 服务端启动成功');
      addLog('📱 设备名: $deviceName');
      addLog('🆔 服务 UUID: $SERVICE_UUID');
      addLog('📊 开始广播服务数据...');

      showSnackBar('BLE 服务端已启动');

      // 模拟客户端连接
      Timer(Duration(seconds: 3), () {
        if (isServerRunning) {
          simulateClientConnection();
        }
      });
    } catch (e) {
      addLog('❌ 启动服务端失败: $e');
      showSnackBar('启动失败: $e');
      setState(() {
        isServerRunning = false;
      });
    }
  }

  void startDataUpdateTimer() {
    dataUpdateTimer?.cancel();
    dataUpdateTimer = Timer.periodic(Duration(seconds: 5), (timer) {
      if (isServerRunning) {
        updateServerData();
        broadcastDataUpdate();
      } else {
        timer.cancel();
      }
    });
  }

  void startHeartbeatTimer() {
    heartbeatTimer?.cancel();
    heartbeatTimer = Timer.periodic(Duration(seconds: 10), (timer) {
      if (isServerRunning) {
        sendHeartbeat();
      } else {
        timer.cancel();
      }
    });
  }

  void updateServerData() {
    setState(() {
      // 模拟传感器数据变化
      double baseTemp = 22.0;
      double tempNoise =
          (DateTime.now().millisecond % 80) / 10.0 - 4.0; // -4 到 +4 度变化
      serverData['temperature'] = double.parse(
        (baseTemp + tempNoise).toStringAsFixed(1),
      );

      double baseHumi = 55.0;
      double humiNoise =
          (DateTime.now().millisecond % 300) / 10.0 - 15.0; // -15 到 +15% 变化
      serverData['humidity'] = double.parse(
        (baseHumi + humiNoise).toStringAsFixed(1),
      );

      int baseBatt = 75;
      int battNoise =
          (DateTime.now().second % 20) - 10; // -10 到 +10% 变化，但确保不低于 0
      int newBatt = (baseBatt + battNoise).clamp(0, 100);
      serverData['battery'] = newBatt;

      serverData['timestamp'] = DateTime.now().millisecondsSinceEpoch;
      serverData['status'] = isServerRunning ? 'broadcasting' : 'idle';
    });
  }

  void broadcastDataUpdate() {
    if (connectedClients.isNotEmpty) {
      String jsonData = jsonEncode({
        'type': 'data_update',
        'data': {
          'temperature': serverData['temperature'],
          'humidity': serverData['humidity'],
          'battery': serverData['battery'],
          'timestamp': serverData['timestamp'],
        },
      });

      addLog(
        '📡 广播数据更新: temp=${serverData['temperature']}°C, batt=${serverData['battery']}%',
      );

      // 模拟向所有连接的客户端发送数据
      for (String client in connectedClients) {
        addLog('  → 发送到客户端: $client');
      }
    }
  }

  void sendHeartbeat() {
    if (connectedClients.isNotEmpty) {
      addLog('💓 发送心跳信号到 ${connectedClients.length} 个客户端');

      Map<String, dynamic> heartbeat = {
        'type': 'heartbeat',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'server_status': 'alive',
        'uptime': DateTime.now()
            .difference(
              DateTime.fromMillisecondsSinceEpoch(
                serverData['timestamp'] - 60000,
              ),
            )
            .inSeconds,
      };

      // 这里可以实际发送心跳数据
    }
  }

  void simulateClientConnection() {
    if (!isServerRunning) return;

    String clientId =
        "Client-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}";
    setState(() {
      connectedClients.add(clientId);
    });

    addLog('🔗 新客户端连接: $clientId');
    addLog('👥 当前连接客户端数: ${connectedClients.length}');

    // 向新客户端发送初始数据
    String initialData = jsonEncode({
      'type': 'welcome',
      'server_info': serverData,
    });
    addLog('📤 发送初始数据到 $clientId');

    // 模拟客户端可能断开连接
    Timer(Duration(seconds: 30 + (DateTime.now().millisecond % 60)), () {
      if (connectedClients.contains(clientId)) {
        setState(() {
          connectedClients.remove(clientId);
        });
        addLog('📱 客户端断开连接: $clientId');
      }
    });
  }

  Future<void> stopServer() async {
    try {
      dataUpdateTimer?.cancel();
      heartbeatTimer?.cancel();

      setState(() {
        isServerRunning = false;
        connectedClients.clear();
      });

      addLog('🛑 BLE 服务端已停止');
      showSnackBar('BLE 服务端已停止');
    } catch (e) {
      addLog('❌ 停止服务端时出错: $e');
    }
  }

  void addLog(String message) {
    if (mounted) {
      setState(() {
        String timestamp = DateTime.now().toLocal().toString().substring(
          11,
          19,
        );
        serverLogs.insert(0, '$timestamp: $message');
        if (serverLogs.length > 150) {
          serverLogs.removeLast();
        }
      });
    }
  }

  void showSnackBar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: Duration(seconds: 3)),
      );
    }
  }

  // UI 构建方法
  Widget buildServerStatusCard() {
    return Card(
      margin: EdgeInsets.all(16),
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            // 服务状态指示器
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isServerRunning ? Colors.green : Colors.grey[300],
                boxShadow: isServerRunning
                    ? [
                        BoxShadow(
                          color: Colors.green.withOpacity(0.3),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                isServerRunning
                    ? Icons.broadcast_on_personal
                    : Icons.portable_wifi_off,
                color: Colors.white,
                size: 40,
              ),
            ),
            SizedBox(height: 16),
            Text(
              isServerRunning ? 'BLE 服务端运行中' : 'BLE 服务端已停止',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: isServerRunning ? Colors.green : Colors.grey[600],
              ),
            ),
            SizedBox(height: 8),
            Text(
              bluetoothEnabled ? '蓝牙已启用' : '蓝牙未启用',
              style: TextStyle(
                color: bluetoothEnabled ? Colors.blue : Colors.red,
                fontSize: 14,
              ),
            ),
            SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatusItem('设备名', deviceName),
                _buildStatusItem('连接数', '${connectedClients.length}'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusItem(String label, String value) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 12)),
        SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ],
    );
  }

  Widget buildSensorDataCard() {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sensors, color: Colors.blue),
                SizedBox(width: 8),
                Text(
                  '传感器数据',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Spacer(),
                if (isServerRunning)
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.green,
                    ),
                  ),
              ],
            ),
            SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildDataWidget(
                  '温度',
                  '${serverData['temperature']}°C',
                  Icons.thermostat,
                  Colors.orange,
                ),
                _buildDataWidget(
                  '湿度',
                  '${serverData['humidity']}%',
                  Icons.water_drop,
                  Colors.blue,
                ),
                _buildDataWidget(
                  '电量',
                  '${serverData['battery']}%',
                  _getBatteryIcon(),
                  _getBatteryColor(),
                ),
              ],
            ),
            SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '最后更新: ${DateTime.fromMillisecondsSinceEpoch(serverData['timestamp']).toString().substring(11, 19)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '状态: ${serverData['status']}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataWidget(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 28, color: color),
        ),
        SizedBox(height: 8),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  IconData _getBatteryIcon() {
    int battery = serverData['battery'];
    if (battery > 75) return Icons.battery_full;
    if (battery > 50) return Icons.battery_5_bar;
    if (battery > 25) return Icons.battery_3_bar;
    return Icons.battery_1_bar;
  }

  Color _getBatteryColor() {
    int battery = serverData['battery'];
    if (battery > 50) return Colors.green;
    if (battery > 20) return Colors.orange;
    return Colors.red;
  }

  Widget buildConnectionsCard() {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.people, color: Colors.purple),
                SizedBox(width: 8),
                Text(
                  '连接的客户端 (${connectedClients.length})',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            SizedBox(height: 12),
            if (connectedClients.isEmpty)
              Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(
                        Icons.people_outline,
                        size: 48,
                        color: Colors.grey[400],
                      ),
                      SizedBox(height: 8),
                      Text(
                        '暂无连接的客户端',
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '等待设备连接...',
                        style: TextStyle(color: Colors.grey[500], fontSize: 12),
                      ),
                    ],
                  ),
                ),
              )
            else
              Column(
                children: connectedClients
                    .map(
                      (client) => Container(
                        margin: EdgeInsets.symmetric(vertical: 4),
                        padding: EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue[50],
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue[200]!),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.smartphone,
                              color: Colors.blue,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(child: Text(client)),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.green,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }

  Widget buildLogsCard() {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.article, color: Colors.green),
                SizedBox(width: 8),
                Text(
                  '服务端日志',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Spacer(),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      serverLogs.clear();
                    });
                  },
                  icon: Icon(Icons.clear, size: 16),
                  label: Text('清空', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            SizedBox(height: 8),
            Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey[50],
                border: Border.all(color: Colors.grey[200]!),
                borderRadius: BorderRadius.circular(8),
              ),
              child: serverLogs.isEmpty
                  ? Center(
                      child: Text(
                        '暂无日志',
                        style: TextStyle(color: Colors.grey[500]),
                      ),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.all(8),
                      itemCount: serverLogs.length,
                      itemBuilder: (context, index) {
                        return Padding(
                          padding: EdgeInsets.symmetric(vertical: 1),
                          child: Text(
                            serverLogs[index],
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              height: 1.2,
                            ),
                          ),
                        );
                      },
                    ),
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
        title: Text('BLE 服务端'),
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(isServerRunning ? Icons.stop_circle : Icons.play_circle),
            onPressed: isServerRunning ? stopServer : startServer,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            buildServerStatusCard(),
            buildSensorDataCard(),
            buildConnectionsCard(),
            buildLogsCard(),
            SizedBox(height: 100), // 为 FAB 留出空间
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isServerRunning ? stopServer : startServer,
        backgroundColor: isServerRunning ? Colors.red[400] : Colors.blue,
        icon: Icon(
          isServerRunning ? Icons.stop : Icons.play_arrow,
          color: Colors.white,
        ),
        label: Text(
          isServerRunning ? '停止服务' : '启动服务',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        elevation: 8,
      ),
    );
  }
}
