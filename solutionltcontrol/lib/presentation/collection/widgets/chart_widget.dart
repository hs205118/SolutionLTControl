import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'dart:math' as math;
import '../../../services/data/data_processor.dart';
import '../device_monitor_view_model.dart';
import '../pages/chart_detail_page.dart';
import '../utils/display_utils.dart';

// LineGroupData 从 device_monitor_view_model.dart 导出
// 用于基于 lineGroupId 的曲线绘制

class ChartWidget extends StatefulWidget {
  final DeviceGroupData device;
  final DeviceMonitorViewModel viewModel;

  const ChartWidget({Key? key, required this.device, required this.viewModel})
      : super(key: key);

  @override
  State<ChartWidget> createState() => _ChartWidgetState();
}

class _ChartWidgetState extends State<ChartWidget> {
  double _baseScale = 1.0;
  double _baseOffset = 0.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chartState = widget.viewModel.getChartViewState(
      widget.device.deviceGroupId,
    );
    final lang = context.watch<DownloadLanguageProvider>();
    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                lang.translate('chart.title'),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                children: [
                  Text(
                    '${lang.translate('chart.latest')}${widget.device.data.length}${lang.translate('table.records')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 全屏查看按钮
                  IconButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChartDetailPage(
                            device: widget.device,
                            viewModel: widget.viewModel,
                          ),
                        ),
                      );
                    },
                    icon: Icon(Icons.fullscreen, color: scheme.primary),
                    tooltip: lang.translate('chart.fullscreen'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 缩放提示
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                lang.translate('chart.gesture_hint'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              ),
              // 重置按钮
              TextButton.icon(
                onPressed: () {
                  widget.viewModel.resetChartViewState(
                    widget.device.deviceGroupId,
                  );
                },
                icon: Icon(Icons.refresh, size: 14, color: scheme.primary),
                label: Text(
                  lang.translate('chart.reset'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 可交互的图表
          GestureDetector(
            onScaleStart: (details) {
              _baseScale = chartState.scale;
              _baseOffset = chartState.offset;
            },
            onScaleUpdate: (details) {
              // 更新缩放
              double newScale = (_baseScale * details.scale).clamp(0.5, 5.0);

              // 更新偏移（水平滑动）
              double newOffset = _baseOffset + details.focalPointDelta.dx;

              // 计算最大偏移范围
              final totalWidth = widget.device.data.length * 10.0 * newScale;
              final viewWidth = MediaQuery.of(context).size.width - 100;
              double maxOffset = 0;
              double minOffset = math.max(
                -(totalWidth - viewWidth),
                -totalWidth,
              );

              newOffset = newOffset.clamp(minOffset, maxOffset);

              widget.viewModel.updateChartViewState(
                widget.device.deviceGroupId,
                chartState.copyWith(scale: newScale, offset: newOffset),
              );
            },
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                color: scheme.surface.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.5 : 1.0,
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
                    formatUnitMaterial(
                      widget.device.data.last.unitName,
                      widget.device.data.last.material,
                    ),
                    chartState: chartState,
                    lineColor: scheme.primary,
                    fillTopColor: scheme.primary.withValues(alpha: 0.3),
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
    final lang = context.read<DownloadLanguageProvider>();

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
          lang.translate('table.header.time'),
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

    // 根据偏移和缩放计算可见数据范围
    final dataPerPixel = data.length / drawWidth;
    final visibleDataCount =
        (drawWidth * dataPerPixel / chartState.scale).round();

    // 计算起始索引
    final offsetRatio =
        (-chartState.offset / (drawWidth * chartState.scale)).clamp(0.0, 1.0);
    final startIndex = ((data.length - visibleDataCount) * offsetRatio)
        .round()
        .clamp(0, data.length - 1);
    final endIndex = (startIndex + visibleDataCount).clamp(0, data.length);

    final visibleData = data.sublist(startIndex, endIndex);

    // 应用平移变换
    canvas.translate(chartState.offset, 0);

    // 绘制数据
    _drawData(canvas, drawRect, visibleData, minValue, valueRange, startIndex);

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
    // 修改时间：2026-07-15  修改原因：报告页展开历史曲线后，
    // 纵轴最大值、最小值等标签原先固定保留 1 位小数，与历史记录
    // 统计区按设备小数位显示不一致。此处统一使用最新数据的小数位。
    final decimalPlaces = data.last.nDecimalPlaces;

    for (int i = 0; i <= 5; i++) {
      double value = minValue + (valueRange * (5 - i) / 5);
      double y = rect.top + (i / 5) * rect.height;

      textPainter.text = TextSpan(
        text: formatChartAxisValue(value, decimalPlaces),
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
    int startIndex,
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

    // 绘制填充、线条和点
    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(linePath, paint);

    // 只在数据点不太密集时绘制点
    if (visibleData.length < 100 && chartState.scale > 0.8) {
      for (Offset point in points) {
        canvas.drawCircle(point, 3, pointPaint);
        canvas.drawCircle(point, 2, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// 修改时间：2026-07-15  修改原因：曲线纵轴与历史记录统计值
// 共用同一数值格式化规则，并保留独立函数以便回归测试覆盖。
String formatChartAxisValue(double value, int decimalPlaces) {
  return formatValue(value, decimalPlaces);
}

// ═══════════════════════════════════════════════════════════════════════════════
// 【基于 LineGroupData 的曲线组件】
// 每个 ChartWidgetForLineGroup 显示一条独立的曲线
// lineGroupId = connectionId + mtypeCode + dtypeCode
// ═══════════════════════════════════════════════════════════════════════════════
class ChartWidgetForLineGroup extends StatefulWidget {
  final LineGroupData lineGroup;
  final DeviceMonitorViewModel viewModel;

  const ChartWidgetForLineGroup({
    Key? key,
    required this.lineGroup,
    required this.viewModel,
  }) : super(key: key);

  @override
  State<ChartWidgetForLineGroup> createState() =>
      _ChartWidgetForLineGroupState();
}

class _ChartWidgetForLineGroupState extends State<ChartWidgetForLineGroup> {
  double _baseScale = 1.0;
  double _baseOffset = 0.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // 使用 lineGroupId 作为 chartViewState 的 key
    final chartState = widget.viewModel.getChartViewState(
      widget.lineGroup.lineGroupId,
    );
    final lang = context.watch<DownloadLanguageProvider>();
    final data = widget.lineGroup.data;

    if (data.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 显示曲线名称（单位名称）
              Text(
                //'${lang.translate('chart.title')} - ${widget.lineGroup.displayName}',
                widget.lineGroup.displayName,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                children: [
                  Text(
                    '${lang.translate('chart.latest')}${data.length}${lang.translate('table.records')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 全屏查看按钮
                  IconButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChartDetailPageForLineGroup(
                            lineGroup: widget.lineGroup,
                            viewModel: widget.viewModel,
                          ),
                        ),
                      );
                    },
                    icon: Icon(Icons.fullscreen, color: scheme.primary),
                    tooltip: lang.translate('chart.fullscreen'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 缩放提示
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                lang.translate('chart.gesture_hint'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              ),
              // 重置按钮
              TextButton.icon(
                onPressed: () {
                  widget.viewModel.resetChartViewState(
                    widget.lineGroup.lineGroupId,
                  );
                },
                icon: Icon(Icons.refresh, size: 14, color: scheme.primary),
                label: Text(
                  lang.translate('chart.reset'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 可交互的图表
          GestureDetector(
            onScaleStart: (details) {
              _baseScale = chartState.scale;
              _baseOffset = chartState.offset;
            },
            onScaleUpdate: (details) {
              // 更新缩放
              double newScale = (_baseScale * details.scale).clamp(0.5, 5.0);

              // 更新偏移（水平滑动）
              double newOffset = _baseOffset + details.focalPointDelta.dx;

              // 计算最大偏移范围
              final totalWidth = data.length * 10.0 * newScale;
              final viewWidth = MediaQuery.of(context).size.width - 100;
              double maxOffset = 0;
              // 当 totalWidth < viewWidth 时，minOffset 可能变正，需确保 minOffset <= maxOffset
              double minOffset = math.min(
                  0.0,
                  math.max(
                    -(totalWidth - viewWidth),
                    -totalWidth,
                  ));

              newOffset = newOffset.clamp(minOffset, maxOffset);

              widget.viewModel.updateChartViewState(
                widget.lineGroup.lineGroupId,
                chartState.copyWith(scale: newScale, offset: newOffset),
              );
            },
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                color: scheme.surface.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.5 : 1.0,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.dividerColor),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CustomPaint(
                  size: Size.infinite,
                  painter: InteractiveLineChartPainter(
                    data,
                    widget.lineGroup.displayUnitName,
                    chartState: chartState,
                    lineColor: scheme.primary,
                    fillTopColor: scheme.primary.withValues(alpha: 0.3),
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
    final data = widget.lineGroup.data;
    final lang = context.read<DownloadLanguageProvider>();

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
          lang.translate('table.header.time'),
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

// ═══════════════════════════════════════════════════════════════════════════════
// 【基于 LineGroupData 的全屏曲线详情页】
// ═══════════════════════════════════════════════════════════════════════════════
class ChartDetailPageForLineGroup extends StatefulWidget {
  final LineGroupData lineGroup;
  final DeviceMonitorViewModel viewModel;

  const ChartDetailPageForLineGroup({
    Key? key,
    required this.lineGroup,
    required this.viewModel,
  }) : super(key: key);

  @override
  State<ChartDetailPageForLineGroup> createState() =>
      _ChartDetailPageForLineGroupState();
}

class _ChartDetailPageForLineGroupState
    extends State<ChartDetailPageForLineGroup> {
  double _baseScale = 1.0;
  double _baseOffset = 0.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chartState = widget.viewModel.getChartViewState(
      widget.lineGroup.lineGroupId,
    );
    final lang = context.watch<DownloadLanguageProvider>();
    final data = widget.lineGroup.data;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.lineGroup.displayName),
        //'${lang.translate('chart.title')} - ${widget.lineGroup.displayName}'),
        actions: [
          IconButton(
            onPressed: () {
              widget.viewModel
                  .resetChartViewState(widget.lineGroup.lineGroupId);
            },
            icon: const Icon(Icons.refresh),
            tooltip: lang.translate('chart.reset'),
          ),
        ],
      ),
      body: data.isEmpty
          ? Center(child: Text(lang.translate('common.no_data')))
          : Column(
              children: [
                // 统计信息
                Container(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStatItem(
                        context,
                        lang.translate('chart_detail.min'),
                        widget.lineGroup.stats.min.toStringAsFixed(
                          widget.lineGroup.stats.nDecimalPlaces,
                        ),
                        scheme.error,
                      ),
                      _buildStatItem(
                        context,
                        lang.translate('chart_detail.max'),
                        widget.lineGroup.stats.max.toStringAsFixed(
                          widget.lineGroup.stats.nDecimalPlaces,
                        ),
                        scheme.primary,
                      ),
                      _buildStatItem(
                        context,
                        lang.translate('chart_detail.avg'),
                        widget.lineGroup.stats.avg.toStringAsFixed(
                          widget.lineGroup.stats.nDecimalPlaces,
                        ),
                        scheme.tertiary,
                      ),
                      _buildStatItem(
                        context,
                        lang.translate('chart_detail.total'),
                        widget.lineGroup.stats.count.toString(),
                        scheme.secondary,
                      ),
                    ],
                  ),
                ),

                // 全屏图表
                Expanded(
                  child: GestureDetector(
                    onScaleStart: (details) {
                      _baseScale = chartState.scale;
                      _baseOffset = chartState.offset;
                    },
                    onScaleUpdate: (details) {
                      double newScale =
                          (_baseScale * details.scale).clamp(0.5, 5.0);
                      double newOffset =
                          _baseOffset + details.focalPointDelta.dx;

                      final totalWidth = data.length * 10.0 * newScale;
                      final viewWidth = MediaQuery.of(context).size.width - 100;
                      double maxOffset = 0;
                      double minOffset = math.max(
                        -(totalWidth - viewWidth),
                        -totalWidth,
                      );

                      newOffset = newOffset.clamp(minOffset, maxOffset);

                      widget.viewModel.updateChartViewState(
                        widget.lineGroup.lineGroupId,
                        chartState.copyWith(scale: newScale, offset: newOffset),
                      );
                    },
                    child: Container(
                      margin: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: InteractiveLineChartPainter(
                            data,
                            widget.lineGroup.displayUnitName,
                            chartState: chartState,
                            lineColor: scheme.primary,
                            fillTopColor: scheme.primary.withValues(alpha: 0.3),
                            gridColor: theme.dividerColor,
                            pointColor: scheme.secondary,
                            textColor: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // 时间轴标签
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatTime(data.first.timestamp),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        lang.translate('table.header.time'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        _formatTime(data.last.timestamp),
                        style: theme.textTheme.bodySmall?.copyWith(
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

  Widget _buildStatItem(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
  }
}
