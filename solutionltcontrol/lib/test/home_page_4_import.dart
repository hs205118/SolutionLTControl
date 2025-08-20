import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:async';

class DeviceMonitorApp4 extends StatefulWidget {
  @override
  State<DeviceMonitorApp4> createState() => _DeviceMonitorApp4State();
}

class _DeviceMonitorApp4State extends State<DeviceMonitorApp4> {
  late Timer _themeTimer;
  int _themeIndex = 0;

  ThemeData _makeTheme({
    required bool dark,
    required Color seed,
    Color? scaffoldBg,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: dark ? Brightness.dark : Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          scaffoldBg ??
          (dark ? const Color(0xFF0F172A) : const Color(0xFFF5F7FA)),
      cardColor: scheme.surface,
      dividerColor: scheme.outline.withOpacity(0.3),
      textTheme: (dark ? ThemeData.dark() : ThemeData.light()).textTheme,
    );
  }

  late final List<ThemeData> themes = [
    // 科技蓝 (深色)
    _makeTheme(
      dark: true,
      seed: const Color(0xFF3B82F6),
      scaffoldBg: const Color(0xFF0F172A),
    ),
    // 清新绿 (浅色)
    _makeTheme(
      dark: false,
      seed: const Color(0xFF10B981),
      scaffoldBg: const Color(0xFFF0FFF4),
    ),
    // 暖日落红 (深色)
    _makeTheme(
      dark: true,
      seed: const Color(0xFFFF5A5F),
      scaffoldBg: const Color(0xFF1C0F0F),
    ),
    // 优雅紫 (浅色)
    _makeTheme(
      dark: false,
      seed: const Color(0xFF7C3AED),
      scaffoldBg: const Color(0xFFF6F0FF),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _themeTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      setState(() {
        _themeIndex = (_themeIndex + 1) % themes.length;
      });
    });
  }

  @override
  void dispose() {
    _themeTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '设备监控',
      theme: themes[_themeIndex],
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
      duration: const Duration(seconds: 2),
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

    for (var device in devices) {
      _generateInitialData(device);
    }
  }

  void _generateInitialData(Device device) {
    final now = DateTime.now();
    final baseValue = device.currentValue;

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

    device.tableData = List.generate(6, (i) {
      double value =
          baseValue + (math.Random().nextDouble() - 0.5) * (baseValue * 0.1);
      return TableRecord(
        time: now.subtract(Duration(minutes: (6 - i) * 3)),
        value: value,
        deviceName: device.deviceName,
      );
    });

    List<double> values = device.chartData.map((d) => d.value).toList();
    device.maxValue = values.reduce(math.max);
    device.minValue = values.reduce(math.min);
    device.averageValue = values.reduce((a, b) => a + b) / values.length;
    device.recordCount = device.chartData.length;
  }

  void _startDataSimulation() {
    dataTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      setState(() {
        for (var device in devices) {
          if (device.isConnected) {
            double variation =
                (math.Random().nextDouble() - 0.5) *
                (device.currentValue * 0.1);
            device.currentValue = math.max(0, device.currentValue + variation);

            device.chartData.add(
              DataPoint(time: DateTime.now(), value: device.currentValue),
            );

            device.tableData.add(
              TableRecord(
                time: DateTime.now(),
                value: device.currentValue,
                deviceName: device.deviceName,
              ),
            );

            if (device.chartData.length > 50) {
              device.chartData.removeAt(0);
            }
            if (device.tableData.length > 20) {
              device.tableData.removeAt(0);
            }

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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '设备监控系统',
            style: theme.textTheme.titleMedium?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          Row(
            children: [
              Icon(Icons.wifi, size: 16, color: scheme.primary),
              const SizedBox(width: 4),
              Text(
                '在线',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceCard(Device device, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isExpanded = expandedDevices[device.id] ?? false;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.surface.withOpacity(0.4),
            (theme.brightness == Brightness.dark
                    ? scheme.surfaceVariant
                    : scheme.secondaryContainer)
                .withOpacity(0.2),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.dividerColor.withOpacity(0.6)),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimatedBuilder(
                      animation: _pulseAnimation,
                      builder: (context, child) {
                        final ok = device.isConnected;
                        final dotColor = ok ? scheme.tertiary : scheme.error;
                        return Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: dotColor.withOpacity(0.5),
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
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            device.deviceName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            device.materialName,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 实时值
                Center(
                  child: Column(
                    children: [
                      Text(
                        '实时值',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            device.currentValue.toStringAsFixed(1),
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: scheme.onSurface,
                              fontSize: 48,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            device.unit,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // 统计信息网格
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: scheme.surfaceVariant.withOpacity(
                      theme.brightness == Brightness.dark ? 0.3 : 0.6,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.dividerColor),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatItem(
                              context,
                              '最大值',
                              device.maxValue.toStringAsFixed(1),
                              device.unit,
                              scheme.error,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 40,
                            color: theme.dividerColor,
                          ),
                          Expanded(
                            child: _buildStatItem(
                              context,
                              '最小值',
                              device.minValue.toStringAsFixed(1),
                              device.unit,
                              scheme.primary,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        height: 1,
                        color: theme.dividerColor,
                        margin: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatItem(
                              context,
                              '平均值',
                              device.averageValue.toStringAsFixed(1),
                              device.unit,
                              scheme.secondary,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 40,
                            color: theme.dividerColor,
                          ),
                          Expanded(
                            child: _buildStatItem(
                              context,
                              '记录数',
                              device.recordCount.toString(),
                              '条',
                              scheme.tertiary,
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

          // 展开/收起
          InkWell(
            onTap: () {
              setState(() {
                expandedDevices[device.id] = !isExpanded;
              });
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: theme.dividerColor)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isExpanded ? '收起详情' : '查看详情',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: Icon(Icons.expand_more, color: scheme.primary),
                  ),
                ],
              ),
            ),
          ),

          // 展开内容
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: isExpanded ? 580 : 0,
            child: isExpanded
                ? Column(
                    children: [
                      _buildLineChart(device),
                      _buildDataTable(device),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    BuildContext context,
    String label,
    String value,
    String unit,
    Color color,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              unit,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLineChart(Device device) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '数值趋势曲线',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '最近${device.chartData.length}条记录',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Chart
          Container(
            height: 180,
            decoration: BoxDecoration(
              color: scheme.surface.withOpacity(
                theme.brightness == Brightness.dark ? 0.5 : 1.0,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: CustomPaint(
              size: Size.infinite,
              painter: LineChartPainter(
                device.chartData,
                device.unit,
                lineColor: scheme.primary,
                fillTopColor: scheme.primary.withOpacity(0.3),
                gridColor: Theme.of(context).dividerColor,
                pointColor: scheme.secondary,
                textColor: scheme.onSurfaceVariant,
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Time axis labels
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatTime(device.chartData.first.time),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                '时间',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                _formatTime(device.chartData.last.time),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      decoration: BoxDecoration(
        color: scheme.surface.withOpacity(
          theme.brightness == Brightness.dark ? 0.6 : 1.0,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceVariant.withOpacity(
                theme.brightness == Brightness.dark ? 0.5 : 0.8,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.table_chart, color: scheme.primary, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      '历史记录',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${device.tableData.length}条',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 表头
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.surfaceVariant.withOpacity(
                theme.brightness == Brightness.dark ? 0.3 : 0.7,
              ),
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    '时间',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    '数值',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    '单位',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),

          // 表体
          SizedBox(
            height: 200,
            child: ListView.builder(
              itemCount: math.min(8, device.tableData.length),
              itemBuilder: (context, index) {
                final record =
                    device.tableData[device.tableData.length - 1 - index];
                final isLatest = index == 0;

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isLatest
                        ? scheme.primary.withOpacity(0.05)
                        : Colors.transparent,
                    border: Border(
                      bottom: BorderSide(
                        color: theme.dividerColor.withOpacity(0.7),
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
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isLatest
                                    ? scheme.primary
                                    : scheme.onSurface,
                                fontWeight: isLatest
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            if (isLatest)
                              Text(
                                '最新',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.tertiary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Text(
                          record.value.toStringAsFixed(1),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isLatest
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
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
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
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

          // 查看更多
          Container(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('共有 ${device.tableData.length} 条历史记录'),
                      backgroundColor: Theme.of(context).colorScheme.primary,
                    ),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '查看全部记录',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios,
                      color: scheme.primary,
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final tabs = [
      {'icon': Icons.dashboard, 'label': '监控'},
      {'icon': Icons.analytics, 'label': '分析'},
      {'icon': Icons.download, 'label': '导出'},
      {'icon': Icons.settings, 'label': '设置'},
    ];

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface.withOpacity(
          theme.brightness == Brightness.dark ? 0.9 : 1.0,
        ),
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: tabs.asMap().entries.map((entry) {
              int index = entry.key;
              Map<String, dynamic> tab = entry.value;
              bool isActive = activeTab == index;

              return GestureDetector(
                onTap: () => setState(() => activeTab = index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? scheme.primary.withOpacity(0.15)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tab['icon'],
                        color: isActive
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        size: 24,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tab['label'],
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: isActive
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Stack(
        children: [
          // 背景装饰（跟随主题）
          Positioned(
            top: -150,
            left: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    scheme.primary.withOpacity(0.08),
                    Colors.transparent,
                  ],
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
                  colors: [
                    scheme.tertiary.withOpacity(0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // 主体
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

  final Color lineColor;
  final Color fillTopColor;
  final Color gridColor;
  final Color pointColor;
  final Color textColor;

  LineChartPainter(
    this.data,
    this.unit, {
    required this.lineColor,
    required this.fillTopColor,
    required this.gridColor,
    required this.pointColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [fillTopColor, Colors.transparent],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final pointPaint = Paint()
      ..color = pointColor
      ..style = PaintingStyle.fill;

    // 计算范围
    double minValue = data.map((d) => d.value).reduce(math.min);
    double maxValue = data.map((d) => d.value).reduce(math.max);
    double valueRange = maxValue - minValue;
    if (valueRange == 0) valueRange = 1;

    // 网格线
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;

    for (int i = 0; i <= 5; i++) {
      double y = size.height - (i / 5) * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (int i = 0; i <= 4; i++) {
      double x = (i / 4) * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    // Path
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

    // 填充 + 曲线
    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(linePath, paint);

    // 数据点
    for (Offset point in points) {
      canvas.drawCircle(point, 3, pointPaint);
      canvas.drawCircle(point, 2, Paint()..color = Colors.white);
    }

    // Y轴标签
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (int i = 0; i <= 5; i++) {
      double value = minValue + (valueRange * i / 5);
      double y = size.height - (i / 5) * size.height;

      textPainter.text = TextSpan(
        text: value.toStringAsFixed(1),
        style: TextStyle(color: textColor, fontSize: 10),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(-35, y - textPainter.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
