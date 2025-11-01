import 'package:flutter/material.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'dart:math' as math;
import '../../../services/data/data_processor.dart';
import '../device_monitor_view_model.dart';

class ChartWidget extends StatefulWidget {
  final DeviceGroupData device;
  final DeviceMonitorViewModel viewModel;

  const ChartWidget({Key? key, required this.device, required this.viewModel})
    : super(key: key);

  @override
  State<ChartWidget> createState() => _ChartWidgetState();
}

class _ChartWidgetState extends State<ChartWidget> {
  double _currentScale = 1.0;
  double _currentOffset = 0.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chartState = widget.viewModel.getChartViewState(
      widget.device.deviceGroupId,
    );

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
                '最近${widget.device.data.length}条记录',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 缩放提示
          Text(
            '双指缩放查看 · 滑动浏览历史',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 12),

          // 可交互的图表
          GestureDetector(
            onScaleStart: (details) {
              _currentScale = chartState.scale;
              _currentOffset = chartState.offset;
            },
            onScaleUpdate: (details) {
              setState(() {
                // 更新缩放
                double newScale = (_currentScale * details.scale).clamp(
                  0.5,
                  5.0,
                );

                // 更新偏移（水平滑动）
                num newOffset = _currentOffset + details.focalPointDelta.dx;

                // 限制偏移范围
                num maxOffset = 0;
                num minOffset = -(widget.device.data.length * newScale - 300)
                    .clamp(0, double.infinity);
                newOffset = newOffset.clamp(minOffset, maxOffset);

                widget.viewModel.updateChartViewState(
                  widget.device.deviceGroupId,
                  chartState.copyWith(
                    scale: newScale,
                    offset: newOffset.toDouble(),
                  ),
                );
              });
            },
            child: Container(
              height: 200,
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
                  painter: InteractiveLineChartPainter(
                    widget.device.data,
                    widget.device.data.last.unitName,
                    chartState: chartState,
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

          const SizedBox(height: 12),

          // 时间轴标签
          _buildTimeLabels(context),
        ],
      ),
    );
  }

  Widget _buildTimeLabels(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final data = widget.device.data;

    if (data.isEmpty) return const SizedBox.shrink();

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          _formatTime(data.first.timestamp),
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
          _formatTime(data.last.timestamp),
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

class InteractiveLineChartPainter extends CustomPainter {
  final List<ParsedData> data;
  final String unit;
  final ChartViewState chartState;
  final Color lineColor;
  final Color fillTopColor;
  final Color gridColor;
  final Color pointColor;
  final Color textColor;

  InteractiveLineChartPainter(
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

    // 留出左侧Y轴标签空间
    const double leftPadding = 50.0;
    const double rightPadding = 10.0;
    const double topPadding = 10.0;
    const double bottomPadding = 10.0;

    final drawWidth = size.width - leftPadding - rightPadding;
    final drawHeight = size.height - topPadding - bottomPadding;

    // 绘制区域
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

    // 添加10%的边距
    final padding = valueRange * 0.1;
    minValue -= padding;
    maxValue += padding;
    valueRange = maxValue - minValue;

    // 绘制网格线
    _drawGrid(canvas, drawRect);

    // 绘制Y轴标签
    _drawYAxisLabels(canvas, drawRect, minValue, maxValue, valueRange);

    // 裁剪绘制区域
    canvas.save();
    canvas.clipRect(drawRect);

    // 计算可见数据点
    final maxVisiblePoints = chartState.maxVisiblePoints;
    final totalPoints = data.length;

    // 根据缩放和偏移计算显示范围
    int startIndex = 0;
    int endIndex = totalPoints;

    if (totalPoints > maxVisiblePoints) {
      final visibleCount = (maxVisiblePoints / chartState.scale).round();
      final offsetRatio = -chartState.offset / (totalPoints * chartState.scale);
      startIndex = (totalPoints * offsetRatio).floor().clamp(
        0,
        totalPoints - visibleCount,
      );
      endIndex = (startIndex + visibleCount).clamp(visibleCount, totalPoints);
    }

    final visibleData = data.sublist(startIndex, endIndex);

    // 绘制数据
    _drawData(canvas, drawRect, visibleData, minValue, valueRange);

    canvas.restore();
  }

  void _drawGrid(Canvas canvas, Rect rect) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;

    // 水平网格线
    for (int i = 0; i <= 5; i++) {
      double y = rect.top + (i / 5) * rect.height;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
    }

    // 垂直网格线
    for (int i = 0; i <= 4; i++) {
      double x = rect.left + (i / 4) * rect.width;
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

    for (int i = 0; i <= 5; i++) {
      double value = minValue + (valueRange * (5 - i) / 5);
      double y = rect.top + (i / 5) * rect.height;

      textPainter.text = TextSpan(
        text: value.toStringAsFixed(1),
        style: TextStyle(color: textColor, fontSize: 10),
      );
      textPainter.layout();

      // 绘制在左侧padding区域内
      textPainter.paint(
        canvas,
        Offset(rect.left - textPainter.width - 8, y - textPainter.height / 2),
      );
    }
  }

  void _drawData(
    Canvas canvas,
    Rect rect,
    List<ParsedData> visibleData,
    double minValue,
    double valueRange,
  ) {
    if (visibleData.isEmpty) return;

    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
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

    for (int i = 0; i < visibleData.length; i++) {
      double x = rect.left + (i / (visibleData.length - 1)) * rect.width;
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

    fillPath.lineTo(rect.right, rect.bottom);
    fillPath.close();

    // 绘制填充、线条和点
    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(linePath, paint);

    // 只在数据点不太密集时绘制点
    if (visibleData.length < 100) {
      for (Offset point in points) {
        canvas.drawCircle(point, 3, pointPaint);
        canvas.drawCircle(point, 2, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
