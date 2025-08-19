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
  final String deviceName;
  final String materialName;
  final String unit;
  double currentValue;
  double maxValue;
  double minValue;
  double averageValue;
  int recordCount;
  List<DataPoint> chartData;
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
    this.isConnected = true,
  }) : chartData = chartData ?? [];
}

class DataPoint {
  final DateTime time;
  final double value;

  DataPoint({required this.time, required this.value});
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

            // 添加新的数据点
            device.chartData.add(
              DataPoint(time: DateTime.now(), value: device.currentValue),
            );

            // 保持最近50个数据点
            if (device.chartData.length > 50) {
              device.chartData.removeAt(0);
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
                    isExpanded ? '收起曲线图' : '查看曲线图',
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

          // 展开内容 - 曲线图
          AnimatedContainer(
            duration: Duration(milliseconds: 300),
            height: isExpanded ? 280 : 0,
            child: isExpanded ? _buildLineChart(device) : SizedBox.shrink(),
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
