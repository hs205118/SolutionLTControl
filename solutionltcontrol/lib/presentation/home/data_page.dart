import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:math' as math;
import 'dart:async';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import '../../../../services/data/data_processor.dart';

class DeviceMonitorScreenOld extends StatefulWidget {
  @override
  _DeviceMonitorScreenOldState createState() => _DeviceMonitorScreenOldState();
}

class _DeviceMonitorScreenOldState extends State<DeviceMonitorScreenOld>
    with TickerProviderStateMixin {
  int activeTab = 0;
  Map<String, bool> expandedDevices = {};
  Map<String, bool> collapsedCards = {}; // 新增：控制卡片折叠状态
  bool allCardsCollapsed = false; // 新增：控制全部卡片状态
  late Timer? dataTimer;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    dataTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  // 新增：切换全部卡片状态
  void _toggleAllCards() {
    setState(() {
      allCardsCollapsed = !allCardsCollapsed;
      final processor = context.read<SimpleDataProcessor>();
      for (var device in processor.listDeviceGroupData) {
        collapsedCards[device.deviceGroupId] = allCardsCollapsed;
      }
    });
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
              _buildToggleAllButton(), // 新增：折叠展开全部按钮
              const SizedBox(width: 4),
            ],
          ),
        ],
      ),
    );
  }

  // 新增：构建折叠展开全部按钮
  Widget _buildToggleAllButton() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ElevatedButton(
        onPressed: _toggleAllCards,
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              allCardsCollapsed ? Icons.expand_more : Icons.expand_less,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              allCardsCollapsed ? '展开全部' : '折叠全部',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceCard(DeviceGroupData device, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isExpanded = expandedDevices[device.deviceGroupId] ?? false;
    final isCardCollapsed = collapsedCards[device.deviceGroupId] ?? false;
    var vLast = device.data.last;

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
          // 卡片标题行 - 新增卡片折叠按钮
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, child) {
                    final ok = true;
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
                        vLast.deviceName,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        vLast.material,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                // 新增：单个卡片折叠按钮
                IconButton(
                  onPressed: () {
                    setState(() {
                      collapsedCards[device.deviceGroupId] = !isCardCollapsed;
                    });
                  },
                  icon: AnimatedRotation(
                    turns: isCardCollapsed ? -0.5 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: Icon(Icons.expand_less, color: scheme.primary),
                  ),
                ),
              ],
            ),
          ),

          // 卡片内容 - 支持折叠
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: isCardCollapsed ? 0 : null,
            child: isCardCollapsed
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      // Header内容
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Text(
                                        vLast.dValue.toStringAsFixed(2),
                                        style: theme.textTheme.displaySmall
                                            ?.copyWith(
                                              color: scheme.onSurface,
                                              fontSize: 48,
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        vLast.unitName,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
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
                                  theme.brightness == Brightness.dark
                                      ? 0.3
                                      : 0.6,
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
                                          device.stats.max.toStringAsFixed(2),
                                          vLast.unitName,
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
                                          device.stats.min.toStringAsFixed(2),
                                          vLast.unitName,
                                          scheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    height: 1,
                                    color: theme.dividerColor,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildStatItem(
                                          context,
                                          '平均值',
                                          device.stats.avg.toStringAsFixed(2),
                                          vLast.unitName,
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
                                          device.stats.count.toString(),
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

                      // 展开/收起详情
                      InkWell(
                        onTap: () {
                          setState(() {
                            expandedDevices[device.deviceGroupId] = !isExpanded;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: theme.dividerColor),
                            ),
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
                                child: Icon(
                                  Icons.expand_more,
                                  color: scheme.primary,
                                ),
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

  Widget _buildLineChart(DeviceGroupData device) {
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
                //'最近${device.chartData.length}条记录',
                "1XXXXXXX", //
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
                //device.chartData,
                //device.unit,
                device.data,
                "1", //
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
                _formatTime(device.data.first.timestamp),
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
                _formatTime(device.data.first.timestamp),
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

  Widget _buildDataTable(DeviceGroupData device) {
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
                    '${device.data.length}条',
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
              itemCount: math.min(8, device.data.length),
              itemBuilder: (context, index) {
                final record = device.data[device.data.length - 1 - index];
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
                              _formatDateTime(record.timestamp),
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
                          "1", // record.value.toStringAsFixed(1),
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
                          "1", //device.unit,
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
                      content: Text('共有 ${device.data.length} 条历史记录'),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final processor = context.watch<SimpleDataProcessor>();
    final ncount = processor.listDeviceGroupData.length;
    if (ncount == 0) {
      return const Center(child: Text("暂无设备数据"));
    }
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
                  itemCount: processor.listDeviceGroupData.length,
                  itemBuilder: (context, index) => _buildDeviceCard(
                    processor.listDeviceGroupData[index],
                    index,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class LineChartPainter extends CustomPainter {
  final List<ParsedData> data;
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
    double minValue = data.map((d) => d.dValue).reduce(math.min);
    double maxValue = data.map((d) => d.dValue).reduce(math.max);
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
      double normalizedValue = (data[i].dValue - minValue) / valueRange;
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
