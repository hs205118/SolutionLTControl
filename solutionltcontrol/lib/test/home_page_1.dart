import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:async';

class DeviceMonitorApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '设备监控',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Color(0xFF0F172A),
        primaryColor: Colors.blue,
        colorScheme: ColorScheme.dark(
          primary: Colors.blue,
          secondary: Colors.blueAccent,
        ),
      ),
      home: DeviceMonitorScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class Device {
  final String id;
  final String name;
  final String version;
  bool isConnected;
  double rssi;
  double temperature;
  double voltage;
  List<DataPoint> chartData;
  List<TableRow> tableData;

  Device({
    required this.id,
    required this.name,
    required this.version,
    this.isConnected = true,
    this.rssi = -45.0,
    this.temperature = 23.5,
    this.voltage = 3.7,
    List<DataPoint>? chartData,
    List<TableRow>? tableData,
  }) : chartData = chartData ?? [],
       tableData = tableData ?? [];
}

class DataPoint {
  final DateTime time;
  final double rssi;
  final double temperature;

  DataPoint({
    required this.time,
    required this.rssi,
    required this.temperature,
  });
}

class TableRow {
  final String time;
  final String rssi;
  final String temperature;
  final String voltage;

  TableRow({
    required this.time,
    required this.rssi,
    required this.temperature,
    required this.voltage,
  });
}

class DeviceMonitorScreen extends StatefulWidget {
  @override
  _DeviceMonitorScreenState createState() => _DeviceMonitorScreenState();
}

class _DeviceMonitorScreenState extends State<DeviceMonitorScreen>
    with TickerProviderStateMixin {
  List<Device> devices = [];
  int selectedDeviceIndex = 0;
  int activeTab = 0;
  Map<String, bool> expandedDevices = {};
  late Timer dataTimer;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _initializeDevices();
    _startDataSimulation();

    _pulseController = AnimationController(
      duration: Duration(seconds: 2),
      vsync: this,
    )..repeat();

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  void _initializeDevices() {
    devices = [
      Device(id: '001', name: 'DeviceName-01', version: '1.0'),
      Device(id: '002', name: 'DeviceName-02', version: '1.1'),
      Device(id: '003', name: 'DeviceName-03', version: '1.2'),
      Device(id: '004', name: 'DeviceName-04', version: '1.0'),
    ];

    // 初始化每个设备的数据
    for (var device in devices) {
      _generateInitialData(device);
    }
  }

  void _generateInitialData(Device device) {
    final now = DateTime.now();
    device.chartData = List.generate(20, (i) {
      return DataPoint(
        time: now.subtract(Duration(seconds: (20 - i) * 5)),
        rssi:
            -40 +
            math.sin(i * 0.5) * 15 +
            (math.Random().nextDouble() - 0.5) * 10,
        temperature:
            20 + math.sin(i * 0.3) * 8 + (math.Random().nextDouble() - 0.5) * 5,
      );
    });

    device.tableData = [
      TableRow(
        time: '11:50:02',
        rssi: '${(device.rssi + 3).toInt()}dBm',
        temperature: '${(device.temperature + 0.1).toStringAsFixed(1)}°C',
        voltage: '${device.voltage.toStringAsFixed(1)}V',
      ),
    ];
  }

  void _startDataSimulation() {
    dataTimer = Timer.periodic(Duration(seconds: 2), (timer) {
      setState(() {
        for (var device in devices) {
          if (device.isConnected) {
            device.rssi += (math.Random().nextDouble() - 0.5) * 10;
            device.temperature += (math.Random().nextDouble() - 0.5) * 2;
            device.voltage = math.max(
              3.0,
              math.min(
                4.2,
                device.voltage + (math.Random().nextDouble() - 0.5) * 0.2,
              ),
            );

            // 更新图表数据
            device.chartData.add(
              DataPoint(
                time: DateTime.now(),
                rssi: device.rssi,
                temperature: device.temperature,
              ),
            );
            if (device.chartData.length > 20) {
              device.chartData.removeAt(0);
            }
          }
        }
      });
    });
  }

  @override
  void dispose() {
    dataTimer.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Color _getSignalColor(double rssi) {
    if (rssi > -30) return Colors.green;
    if (rssi > -50) return Colors.green;
    if (rssi > -70) return Colors.yellow;
    return Colors.red;
  }

  Widget _buildStatusBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 40, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('未插卡', style: TextStyle(color: Colors.grey[400], fontSize: 14)),
          Row(
            children: [
              Icon(Icons.wifi, size: 16, color: Colors.grey[400]),
              SizedBox(width: 4),
              Icon(
                Icons.signal_cellular_alt,
                size: 16,
                color: Colors.grey[400],
              ),
              SizedBox(width: 8),
              Text(
                '中午11:50',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceCard(Device device, int index) {
    bool isExpanded = expandedDevices[device.id] ?? false;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.grey[800]!.withOpacity(0.3),
            Colors.grey[800]!.withOpacity(0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[700]!.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          // 设备头部信息
          Container(
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, child) {
                    return Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: device.isConnected ? Colors.green : Colors.red,
                        shape: BoxShape.circle,
                      ),
                      transform: Matrix4.identity()
                        ..scale(_pulseAnimation.value),
                    );
                  },
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.name,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '版本 ${device.version} • ${device.isConnected ? "在线" : "离线"}',
                        style: TextStyle(color: Colors.grey[400], fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.red, Colors.red[700]!],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    device.isConnected ? '断开' : '连接',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 数据卡片网格
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 1.5,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: [
                _buildDataCard(
                  '信号强度',
                  '${device.rssi.toInt()}',
                  'dBm',
                  Icons.signal_cellular_alt,
                  _getSignalColor(device.rssi),
                ),
                _buildDataCard(
                  '温度',
                  device.temperature.toStringAsFixed(1),
                  '°C',
                  Icons.thermostat,
                  Colors.orange,
                ),
                _buildDataCard(
                  '电压',
                  device.voltage.toStringAsFixed(1),
                  'V',
                  Icons.flash_on,
                  Colors.green,
                ),
                _buildDataCard(
                  '质量',
                  '${_getSignalQuality(device.rssi)}',
                  '/4',
                  Icons.speed,
                  Colors.purple,
                ),
              ],
            ),
          ),

          // 展开/收起按钮
          InkWell(
            onTap: () {
              setState(() {
                expandedDevices[device.id] = !isExpanded;
              });
            },
            child: Container(
              padding: EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isExpanded ? '收起详情' : '展开详情',
                    style: TextStyle(
                      color: Colors.blue[400],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(width: 8),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0,
                    duration: Duration(milliseconds: 300),
                    child: Icon(Icons.expand_more, color: Colors.blue[400]),
                  ),
                ],
              ),
            ),
          ),

          // 展开内容
          AnimatedContainer(
            duration: Duration(milliseconds: 300),
            height: isExpanded ? null : 0,
            child: isExpanded
                ? Column(
                    children: [
                      _buildMiniChart(device),
                      _buildDataTable(device),
                    ],
                  )
                : SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildDataCard(
    String title,
    String value,
    String unit,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.grey[800]!.withOpacity(0.5),
            Colors.grey[900]!.withOpacity(0.3),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[700]!.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 20),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '↗',
                  style: TextStyle(color: Colors.green, fontSize: 10),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(title, style: TextStyle(color: Colors.grey[400], fontSize: 10)),
          SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(width: 4),
              Text(
                unit,
                style: TextStyle(color: Colors.grey[400], fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniChart(Device device) {
    return Container(
      margin: EdgeInsets.all(16),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[800]!.withOpacity(0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[700]!.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '信号强度趋势',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Icon(Icons.bar_chart, color: Colors.blue[400], size: 16),
            ],
          ),
          SizedBox(height: 16),
          Container(
            height: 80,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: device.chartData.map((point) {
                double normalizedHeight = ((point.rssi + 100) / 70).clamp(
                  0.0,
                  1.0,
                );
                return Container(
                  width: 6,
                  height: normalizedHeight * 60 + 8,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.blue, Colors.cyan],
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataTable(Device device) {
    return Container(
      margin: EdgeInsets.fromLTRB(16, 0, 16, 16),
      decoration: BoxDecoration(
        color: Colors.grey[800]!.withOpacity(0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[700]!.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey[700]!.withOpacity(0.3),
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '时间',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'RSSI',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    '温度',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    '电压',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...device.tableData
              .map(
                (row) => Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Colors.grey[700]!.withOpacity(0.3),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.time,
                          style: TextStyle(
                            color: Colors.grey[300],
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          row.rssi,
                          style: TextStyle(
                            color: Colors.blue[400],
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          row.temperature,
                          style: TextStyle(
                            color: Colors.orange[400],
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          row.voltage,
                          style: TextStyle(
                            color: Colors.green[400],
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation() {
    final tabs = [
      {'icon': Icons.home, 'label': '主页'},
      {'icon': Icons.qr_code_scanner, 'label': '扫描'},
      {'icon': Icons.download, 'label': '导出'},
      {'icon': Icons.settings, 'label': '设置'},
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[900]!.withOpacity(0.8),
        border: Border(
          top: BorderSide(color: Colors.grey[700]!.withOpacity(0.3)),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: tabs.asMap().entries.map((entry) {
              int index = entry.key;
              Map<String, dynamic> tab = entry.value;
              bool isActive = activeTab == index;

              return GestureDetector(
                onTap: () => setState(() => activeTab = index),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.blue.withOpacity(0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tab['icon'],
                        color: isActive ? Colors.blue[400] : Colors.grey[400],
                        size: 20,
                      ),
                      SizedBox(height: 4),
                      Text(
                        tab['label'],
                        style: TextStyle(
                          color: isActive ? Colors.blue[400] : Colors.grey[400],
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  int _getSignalQuality(double rssi) {
    if (rssi > -30) return 4;
    if (rssi > -50) return 3;
    if (rssi > -70) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF0F172A),
      body: Stack(
        children: [
          // 背景装饰
          Positioned(
            top: -100,
            left: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Colors.blue.withOpacity(0.1), Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -100,
            right: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Colors.purple.withOpacity(0.1), Colors.transparent],
                ),
              ),
            ),
          ),

          // 主要内容
          Column(
            children: [
              _buildStatusBar(),
              Expanded(
                child: ListView.builder(
                  itemCount: devices.length,
                  itemBuilder: (context, index) =>
                      _buildDeviceCard(devices[index], index),
                ),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavigation(),
    );
  }
}
