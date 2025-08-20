import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:async';

class DeviceMonitorApp4 extends StatelessWidget {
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
  final String deviceName;
  final String materialName;
  final String unit;
  double currentValue;
  double maxValue;
  double minValue;
  double averageValue;
  int recordCount;
  List<DataPoint> chartData;
  List<TableRecord> tableData;
  bool isConnected;

  Device({
    required this.id,
    required this.deviceName,
    required this.materialName,
    required this.unit,
    this.currentValue = 0.0,
    this.maxValue = 0.0,
    this.minValue = 0.0,
    this.averageValue = 0.0,
    this.recordCount = 0,
    List<DataPoint>? chartData,
    List<TableRecord>? tableData,
    this.isConnected = true,
  }) : chartData = chartData ?? [],
       tableData = tableData ?? [];
}

class DataPoint {
  final DateTime time;
  final double value;

  DataPoint({required this.time, required this.value});
}

class TableRecord {
  final DateTime time;
  final double value;
  final String deviceName;

  TableRecord({
    required this.time,
    required this.value,
    required this.deviceName,
  });
}

class DeviceMonitorScreen extends StatefulWidget {
  @override
  _DeviceMonitorScreenState createState() => _DeviceMonitorScreenState();
}

class _DeviceMonitorScreenState extends State<DeviceMonitorScreen>
    with TickerProviderStateMixin {
  List<Device> devices = [];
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
      Device(
        id: '001',
        deviceName: '温度传感器-01',
        materialName: '环境温度',
        unit: '°C',
        currentValue: 23.5,
      ),
      Device(
        id: '002',
        deviceName: '压力传感器-01',
        materialName: '管道压力',
        unit: 'MPa',
        currentValue: 2.3,
      ),
      Device(
        id: '003',
        deviceName: '流量计-01',
        materialName: '液体流量',
        unit: 'L/min',
        currentValue: 45.8,
      ),
      Device(
        id: '004',
        deviceName: 'pH传感器-01',
        materialName: 'pH值',
        unit: 'pH',
        currentValue: 7.2,
      ),
    ];

    // 初始化每个设备的数据
    for (var device in devices) {
      _generateInitialData(device);
    }
  }

  void _generateInitialData(Device device) {
    final now = DateTime.now();
    final baseValue = device.currentValue;

    // 生成初始图表数据
    device.chartData = List.generate(30, (i) {
      double value =
          baseValue +
          math.sin(i * 0.2) * (baseValue * 0.1) +
          (math.Random().nextDouble() - 0.5) * (baseValue * 0.05);
      return DataPoint(
        time: now.subtract(Duration(minutes: (30 - i) * 2)),
        value: value,
      );
    });

    // 生成初始表格数据
    device.tableData = List.generate(6, (i) {
      double value =
          baseValue + (math.Random().nextDouble() - 0.5) * (baseValue * 0.1);
      return TableRecord(
        time: now.subtract(Duration(minutes: (6 - i) * 3)),
        value: value,
        deviceName: device.deviceName,
      );
    });

    // 计算统计值
    List<double> values = device.chartData.map((d) => d.value).toList();
    device.maxValue = values.reduce(math.max);
    device.minValue = values.reduce(math.min);
    device.averageValue = values.reduce((a, b) => a + b) / values.length;
    device.recordCount = device.chartData.length;
  }

  void _startDataSimulation() {
    dataTimer = Timer.periodic(Duration(seconds: 3), (timer) {
      setState(() {
        for (var device in devices) {
          if (device.isConnected) {
            // 更新当前值
            double variation =
                (math.Random().nextDouble() - 0.5) *
                (device.currentValue * 0.1);
            device.currentValue = math.max(0, device.currentValue + variation);

            // 添加新的图表数据点
            device.chartData.add(
              DataPoint(time: DateTime.now(), value: device.currentValue),
            );

            // 添加新的表格记录
            device.tableData.add(
              TableRecord(
                time: DateTime.now(),
                value: device.currentValue,
                deviceName: device.deviceName,
              ),
            );

            // 保持最近50个图表数据点
            if (device.chartData.length > 50) {
              device.chartData.removeAt(0);
            }

            // 保持最近20条表格记录
            if (device.tableData.length > 20) {
              device.tableData.removeAt(0);
            }

            // 重新计算统计值
            List<double> values = device.chartData.map((d) => d.value).toList();
            device.maxValue = values.reduce(math.max);
            device.minValue = values.reduce(math.min);
            device.averageValue =
                values.reduce((a, b) => a + b) / values.length;
            device.recordCount = device.chartData.length;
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

  Widget _buildStatusBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 40, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '设备监控系统',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Row(
            children: [
              Icon(Icons.wifi, size: 16, color: Colors.green),
              SizedBox(width: 4),
              Text('在线', style: TextStyle(color: Colors.green, fontSize: 12)),
              SizedBox(width: 12),
              Text(
                '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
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
            Colors.grey[800]!.withOpacity(0.4),
            Colors.grey[900]!.withOpacity(0.2),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey[600]!.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 10,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // 设备头部信息
          Container(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimatedBuilder(
                      animation: _pulseAnimation,
                      builder: (context, child) {
                        return Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: device.isConnected
                                ? Colors.green
                                : Colors.red,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: device.isConnected
                                    ? Colors.green.withOpacity(0.5)
                                    : Colors.red.withOpacity(0.5),
                                blurRadius: 8,
                                spreadRadius: 2,
                              ),
                            ],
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
                            device.deviceName,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            device.materialName,
                            style: TextStyle(
                              color: Colors.grey[300],
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 20),

                // 实时值 - 大号显示
                Center(
                  child: Column(
                    children: [
                      Text(
                        '实时值',
                        style: TextStyle(color: Colors.grey[400], fontSize: 14),
                      ),
                      SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            device.currentValue.toStringAsFixed(1),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 48,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 8),
                          Text(
                            device.unit,
                            style: TextStyle(
                              color: Colors.grey[300],
                              fontSize: 20,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 20),

                // 统计信息网格
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey[800]!.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.grey[600]!.withOpacity(0.2),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatItem(
                              '最大值',
                              device.maxValue.toStringAsFixed(1),
                              device.unit,
                              Colors.red[400]!,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 40,
                            color: Colors.grey[600],
                          ),
                          Expanded(
                            child: _buildStatItem(
                              '最小值',
                              device.minValue.toStringAsFixed(1),
                              device.unit,
                              Colors.blue[400]!,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        height: 1,
                        color: Colors.grey[600],
                        margin: EdgeInsets.symmetric(vertical: 12),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatItem(
                              '平均值',
                              device.averageValue.toStringAsFixed(1),
                              device.unit,
                              Colors.green[400]!,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 40,
                            color: Colors.grey[600],
                          ),
                          Expanded(
                            child: _buildStatItem(
                              '记录数',
                              device.recordCount.toString(),
                              '条',
                              Colors.purple[400]!,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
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
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: Colors.grey[600]!.withOpacity(0.3)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isExpanded ? '收起详情' : '查看详情',
                    style: TextStyle(
                      color: Colors.blue[400],
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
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

          // 展开内容 - 曲线图和表格
          AnimatedContainer(
            duration: Duration(milliseconds: 300),
            height: isExpanded ? 580 : 0,
            child: isExpanded
                ? Column(
                    children: [
                      _buildLineChart(device),
                      _buildDataTable(device),
                    ],
                  )
                : SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, String unit, Color color) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: Colors.grey[400], fontSize: 12)),
        SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(width: 4),
            Text(unit, style: TextStyle(color: Colors.grey[400], fontSize: 12)),
          ],
        ),
      ],
    );
  }

  Widget _buildLineChart(Device device) {
    return Container(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '数值趋势曲线',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '最近${device.chartData.length}条记录',
                style: TextStyle(color: Colors.grey[400], fontSize: 12),
              ),
            ],
          ),
          SizedBox(height: 20),

          // 曲线图容器
          Container(
            height: 180,
            decoration: BoxDecoration(
              color: Colors.grey[900]!.withOpacity(0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey[600]!.withOpacity(0.3)),
            ),
            child: CustomPaint(
              size: Size.infinite,
              painter: LineChartPainter(device.chartData, device.unit),
            ),
          ),

          SizedBox(height: 12),

          // 时间轴标签
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatTime(device.chartData.first.time),
                style: TextStyle(color: Colors.grey[400], fontSize: 10),
              ),
              Text(
                '时间',
                style: TextStyle(color: Colors.grey[400], fontSize: 10),
              ),
              Text(
                _formatTime(device.chartData.last.time),
                style: TextStyle(color: Colors.grey[400], fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  String _formatDateTime(DateTime time) {
    return '${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
  }

  Widget _buildDataTable(Device device) {
    return Container(
      margin: EdgeInsets.fromLTRB(20, 10, 20, 20),
      decoration: BoxDecoration(
        color: Colors.grey[900]!.withOpacity(0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[600]!.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 表格标题
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey[800]!.withOpacity(0.5),
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.table_chart, color: Colors.blue[400], size: 18),
                    SizedBox(width: 8),
                    Text(
                      '历史记录',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${device.tableData.length}条',
                    style: TextStyle(color: Colors.blue[400], fontSize: 12),
                  ),
                ),
              ],
            ),
          ),

          // 表格头部
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.grey[700]!.withOpacity(0.3),
              border: Border(
                bottom: BorderSide(color: Colors.grey[600]!.withOpacity(0.3)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    '时间',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    '数值',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    '单位',
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),

          // 表格数据 - 最近8条记录
          Container(
            height: 200,
            child: ListView.builder(
              itemCount: math.min(8, device.tableData.length),
              itemBuilder: (context, index) {
                final record =
                    device.tableData[device.tableData.length - 1 - index];
                final isLatest = index == 0;

                return Container(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: isLatest
                        ? Colors.blue.withOpacity(0.05)
                        : Colors.transparent,
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.grey[600]!.withOpacity(0.2),
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatDateTime(record.time),
                              style: TextStyle(
                                color: isLatest
                                    ? Colors.blue[400]
                                    : Colors.grey[300],
                                fontSize: 11,
                                fontWeight: isLatest
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            if (isLatest)
                              Text(
                                '最新',
                                style: TextStyle(
                                  color: Colors.green[400],
                                  fontSize: 9,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Text(
                          record.value.toStringAsFixed(1),
                          style: TextStyle(
                            color: isLatest ? Colors.white : Colors.grey[400],
                            fontSize: 12,
                            fontWeight: isLatest
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Text(
                          device.unit,
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // 查看更多按钮
          Container(
            padding: EdgeInsets.all(12),
            child: Center(
              child: TextButton(
                onPressed: () {
                  // 这里可以添加查看更多记录的功能
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('共有 ${device.tableData.length} 条历史记录'),
                      backgroundColor: Colors.blue[600],
                    ),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '查看全部记录',
                      style: TextStyle(color: Colors.blue[400], fontSize: 12),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios,
                      color: Colors.blue[400],
                      size: 12,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation() {
    final tabs = [
      {'icon': Icons.dashboard, 'label': '监控'},
      {'icon': Icons.analytics, 'label': '分析'},
      {'icon': Icons.download, 'label': '导出'},
      {'icon': Icons.settings, 'label': '设置'},
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[900]!.withOpacity(0.9),
        border: Border(
          top: BorderSide(color: Colors.grey[600]!.withOpacity(0.3)),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: tabs.asMap().entries.map((entry) {
              int index = entry.key;
              Map<String, dynamic> tab = entry.value;
              bool isActive = activeTab == index;

              return GestureDetector(
                onTap: () => setState(() => activeTab = index),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.blue.withOpacity(0.15)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tab['icon'],
                        color: isActive ? Colors.blue[400] : Colors.grey[400],
                        size: 24,
                      ),
                      SizedBox(height: 6),
                      Text(
                        tab['label'],
                        style: TextStyle(
                          color: isActive ? Colors.blue[400] : Colors.grey[400],
                          fontSize: 12,
                          fontWeight: isActive
                              ? FontWeight.w600
                              : FontWeight.normal,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF0F172A),
      body: Stack(
        children: [
          // 背景装饰
          Positioned(
            top: -150,
            left: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Colors.blue.withOpacity(0.08), Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -150,
            right: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Colors.purple.withOpacity(0.08), Colors.transparent],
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

class LineChartPainter extends CustomPainter {
  final List<DataPoint> data;
  final String unit;

  LineChartPainter(this.data, this.unit);

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final paint = Paint()
      ..color = Colors.blue[400]!
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [Colors.blue[400]!.withOpacity(0.3), Colors.transparent],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final pointPaint = Paint()
      ..color = Colors.blue[300]!
      ..style = PaintingStyle.fill;

    // 计算数据范围
    double minValue = data.map((d) => d.value).reduce(math.min);
    double maxValue = data.map((d) => d.value).reduce(math.max);
    double valueRange = maxValue - minValue;
    if (valueRange == 0) valueRange = 1;

    // 绘制网格线
    final gridPaint = Paint()
      ..color = Colors.grey[600]!.withOpacity(0.3)
      ..strokeWidth = 0.5;

    for (int i = 0; i <= 5; i++) {
      double y = size.height - (i / 5) * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (int i = 0; i <= 4; i++) {
      double x = (i / 4) * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    // 创建路径
    Path linePath = Path();
    Path fillPath = Path();
    List<Offset> points = [];

    for (int i = 0; i < data.length; i++) {
      double x = (i / (data.length - 1)) * size.width;
      double normalizedValue = (data[i].value - minValue) / valueRange;
      double y = size.height - (normalizedValue * size.height);

      points.add(Offset(x, y));

      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }

    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    // 绘制填充区域
    canvas.drawPath(fillPath, fillPaint);

    // 绘制曲线
    canvas.drawPath(linePath, paint);

    // 绘制数据点
    for (Offset point in points) {
      canvas.drawCircle(point, 3, pointPaint);
      canvas.drawCircle(point, 2, Paint()..color = Colors.white);
    }

    // 绘制Y轴标签
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (int i = 0; i <= 5; i++) {
      double value = minValue + (valueRange * i / 5);
      double y = size.height - (i / 5) * size.height;

      textPainter.text = TextSpan(
        text: value.toStringAsFixed(1),
        style: TextStyle(color: Colors.grey[400], fontSize: 10),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(-35, y - textPainter.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
