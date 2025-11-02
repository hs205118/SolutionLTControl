import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/data/repositories/alarm_config.dart';
import 'dart:math' as math;
import 'dart:async';
import '../../../../services/data/data_processor.dart';
import '../../../config/download_language_provider.dart';
import '../device_monitor_view_model.dart';

class ChartDetailPage extends StatefulWidget {
  final DeviceGroupData device;
  final DeviceMonitorViewModel viewModel;

  const ChartDetailPage({
    Key? key,
    required this.device,
    required this.viewModel,
  }) : super(key: key);

  @override
  State<ChartDetailPage> createState() => _ChartDetailPageState();
}

class _ChartDetailPageState extends State<ChartDetailPage> {
  double _baseScale = 1.0;
  double _baseOffset = 0.0;
  ChartViewState _localChartState = ChartViewState();
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // 初始化本地图表状态
    _localChartState = widget.viewModel.getChartViewState(
      widget.device.deviceGroupId,
    );

    // 启动自动刷新
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {}); // 每秒刷新UI
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  // 获取最新的设备数据
  DeviceGroupData get _currentDevice {
    final processor = context.read<SimpleDataProcessor>();
    return processor.listDeviceGroupData.firstWhere(
      (d) => d.deviceGroupId == widget.device.deviceGroupId,
      orElse: () => widget.device,
    );
  }

  // 辅助方法：根据告警配置获取颜色
  Color _getAlarmColor(double value, AlarmConfig? config, ColorScheme scheme) {
    if (config == null) {
      return scheme.onSurface; // 默认颜色
    }

    // 检查是否超过最大值
    if (config.enableMaxAlarm && value >= config.maxValue) {
      return _parseColor(config.maxAlarmColor, scheme.error);
    }

    // 检查是否低于最小值
    if (config.enableMinAlarm && value <= config.minValue) {
      return _parseColor(config.minAlarmColor, scheme.primary);
    }

    return scheme.onSurface; // 正常范围内的颜色
  }

  // 解析颜色字符串
  Color _parseColor(String colorStr, Color defaultColor) {
    try {
      final hexColor = colorStr.replaceAll('#', '');
      if (hexColor.length == 6) {
        return Color(int.parse('FF$hexColor', radix: 16));
      } else if (hexColor.length == 8) {
        return Color(int.parse(hexColor, radix: 16));
      }
    } catch (e) {
      // 解析失败返回默认颜色
    }
    return defaultColor;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final device = _currentDevice; // 使用最新数据
    final vLast = device.data.isNotEmpty
        ? device.data.last
        : widget.device.data.last;
    final configStorageProvider = context.watch<ConfigStorageProvider>();

    final config = configStorageProvider.getAlarmConfig(vLast.mtypeCode);

    final realtimeColor = _getAlarmColor(vLast.dValue, config, scheme);
    final maxColor = _getAlarmColor(device.stats.max, config, scheme);
    final minColor = _getAlarmColor(device.stats.min, config, scheme);
    final avgColor = _getAlarmColor(device.stats.avg, config, scheme);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vLast.deviceName),
            Text(
              vLast.material,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          // 实时刷新指示器
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: scheme.tertiary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: scheme.tertiary.withOpacity(0.5),
                          blurRadius: 4,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    lang.translate('chart_detail.realtime'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() {
                _localChartState = ChartViewState();
              });
            },
            icon: const Icon(Icons.refresh),
            tooltip: lang.translate('chart_detail.reset_view'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 实时数值显示 - 添加动画和告警颜色
          Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  lang.translate('chart_detail.realtime_value'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(scale: animation, child: child),
                    );
                  },
                  child: Row(
                    key: ValueKey(vLast.dValue),
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        vLast.dValue.toStringAsFixed(vLast.nDecimalPlaces),
                        style: theme.textTheme.displayLarge?.copyWith(
                          color: realtimeColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        vLast.unitName,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: realtimeColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${lang.translate('chart_detail.updated_at')}: ${_formatTime(vLast.timestamp)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),

          // 统计信息 - 添加动画和告警颜色
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    context,
                    lang.translate('chart_detail.max'),
                    device.stats.max.toStringAsFixed(vLast.nDecimalPlaces),
                    maxColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    context,
                    lang.translate('chart_detail.min'),
                    device.stats.min.toStringAsFixed(vLast.nDecimalPlaces),
                    minColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    context,
                    lang.translate('chart_detail.avg'),
                    device.stats.avg.toStringAsFixed(vLast.nDecimalPlaces),
                    avgColor,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 操作提示
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  lang.translate('chart_detail.gesture_hint'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      '${lang.translate('chart_detail.total')}: ${device.data.length}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${lang.translate('chart_detail.scale')}: ${_localChartState.scale.toStringAsFixed(1)}x',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 大图表
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GestureDetector(
                onScaleStart: (details) {
                  _baseScale = _localChartState.scale;
                  _baseOffset = _localChartState.offset;
                },
                onScaleUpdate: (details) {
                  setState(() {
                    // 更新缩放
                    double newScale = (_baseScale * details.scale).clamp(
                      0.5,
                      10.0,
                    );

                    // 更新偏移
                    double newOffset = _baseOffset + details.focalPointDelta.dx;

                    // 计算最大偏移范围
                    final totalWidth = device.data.length * 10.0 * newScale;
                    final viewWidth = MediaQuery.of(context).size.width - 100;
                    double maxOffset = 0;
                    double minOffset = math.max(
                      -(totalWidth - viewWidth),
                      -totalWidth,
                    );

                    newOffset = newOffset.clamp(minOffset, maxOffset);

                    _localChartState = _localChartState.copyWith(
                      scale: newScale,
                      offset: newOffset,
                    );
                  });
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surface.withOpacity(
                      theme.brightness == Brightness.dark ? 0.5 : 1.0,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.dividerColor),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: DetailChartPainter(
                        device.data,
                        device.data.last.unitName,
                        chartState: _localChartState,
                        lineColor: scheme.primary,
                        fillTopColor: scheme.primary.withOpacity(0.3),
                        gridColor: theme.dividerColor,
                        pointColor: scheme.secondary,
                        textColor: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 时间范围
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${lang.translate('chart_detail.start')}: ${_formatDateTime(device.data.first.timestamp)}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${lang.translate('chart_detail.end')}: ${_formatDateTime(device.data.last.timestamp)}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceVariant.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, animation) {
              return FadeTransition(opacity: animation, child: child);
            },
            child: Text(
              value,
              key: ValueKey(value),
              style: theme.textTheme.titleLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
  }

  String _formatDateTime(DateTime time) {
    return '${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

// 详情页面专用的图表绘制器
class DetailChartPainter extends CustomPainter {
  final List<ParsedData> data;
  final String unit;
  final ChartViewState chartState;
  final Color lineColor;
  final Color fillTopColor;
  final Color gridColor;
  final Color pointColor;
  final Color textColor;

  DetailChartPainter(
    this.data,
    this.unit, {
    required this.chartState,
    required this.lineColor,
    required this.fillTopColor,
    required this.gridColor,
    required this.pointColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    const double leftPadding = 60.0;
    const double rightPadding = 20.0;
    const double topPadding = 20.0;
    const double bottomPadding = 20.0;

    final drawWidth = size.width - leftPadding - rightPadding;
    final drawHeight = size.height - topPadding - bottomPadding;
    final drawRect = Rect.fromLTWH(
      leftPadding,
      topPadding,
      drawWidth,
      drawHeight,
    );

    // 计算数据范围
    double minValue = data.map((d) => d.dValue).reduce(math.min);
    double maxValue = data.map((d) => d.dValue).reduce(math.max);
    double valueRange = maxValue - minValue;
    if (valueRange == 0) valueRange = 1;

    final padding = valueRange * 0.1;
    minValue -= padding;
    maxValue += padding;
    valueRange = maxValue - minValue;

    // 绘制网格
    _drawGrid(canvas, drawRect);

    // 绘制Y轴标签 - 使用正确的小数位数
    _drawYAxisLabels(canvas, drawRect, minValue, maxValue, valueRange);

    // 裁剪并绘制数据
    canvas.save();
    canvas.clipRect(drawRect);

    final dataPerPixel = data.length / drawWidth;
    final visibleDataCount = (drawWidth * dataPerPixel / chartState.scale)
        .round();
    final offsetRatio = (-chartState.offset / (drawWidth * chartState.scale))
        .clamp(0.0, 1.0);
    final startIndex = ((data.length - visibleDataCount) * offsetRatio)
        .round()
        .clamp(0, data.length - 1);
    final endIndex = (startIndex + visibleDataCount).clamp(0, data.length);

    final visibleData = data.sublist(startIndex, endIndex);

    canvas.translate(chartState.offset, 0);
    _drawData(canvas, drawRect, visibleData, minValue, valueRange, startIndex);
    canvas.restore();
  }

  void _drawGrid(Canvas canvas, Rect rect) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;

    for (int i = 0; i <= 10; i++) {
      double y = rect.top + (i / 10) * rect.height;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
    }

    for (int i = 0; i <= 8; i++) {
      double x = rect.left + (i / 8) * rect.width;
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), gridPaint);
    }
  }

  void _drawYAxisLabels(
    Canvas canvas,
    Rect rect,
    double minValue,
    double maxValue,
    double valueRange,
  ) {
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    // 使用数据的小数位数
    final decimalPlaces = data.isNotEmpty ? data.first.nDecimalPlaces : 1;

    for (int i = 0; i <= 10; i++) {
      double value = minValue + (valueRange * (10 - i) / 10);
      double y = rect.top + (i / 10) * rect.height;

      textPainter.text = TextSpan(
        text: value.toStringAsFixed(decimalPlaces),
        style: TextStyle(color: textColor, fontSize: 11),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(rect.left - textPainter.width - 10, y - textPainter.height / 2),
      );
    }
  }

  void _drawData(
    Canvas canvas,
    Rect rect,
    List<ParsedData> visibleData,
    double minValue,
    double valueRange,
    int startIndex,
  ) {
    if (visibleData.isEmpty) return;

    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [fillTopColor, Colors.transparent],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(rect);

    final pointPaint = Paint()
      ..color = pointColor
      ..style = PaintingStyle.fill;

    Path linePath = Path();
    Path fillPath = Path();
    List<Offset> points = [];

    final pointWidth = rect.width * chartState.scale / data.length;

    for (int i = 0; i < visibleData.length; i++) {
      double x = rect.left + ((startIndex + i) * pointWidth);
      double normalizedValue = (visibleData[i].dValue - minValue) / valueRange;
      double y = rect.bottom - (normalizedValue * rect.height);

      points.add(Offset(x, y));

      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, rect.bottom);
        fillPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }

    if (visibleData.isNotEmpty) {
      fillPath.lineTo(points.last.dx, rect.bottom);
      fillPath.close();
    }

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(linePath, paint);

    if (visibleData.length < 150 && chartState.scale > 0.8) {
      for (Offset point in points) {
        canvas.drawCircle(point, 4, pointPaint);
        canvas.drawCircle(point, 3, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
