import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/core/utils/platform_utils.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/presentation/collection/device_monitor_view_model.dart';
import 'package:solutionltcontrol/presentation/collection/utils/display_utils.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/chart_widget.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/data_table_widget.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/device_grid_fullscreen_scope.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/realtime_data_widget.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';

class MonitorBoardStats {
  final double? min;
  final double? max;
  final double? avg;
  final int? count;
  final int decimalPlaces;

  const MonitorBoardStats({
    this.min,
    this.max,
    this.avg,
    this.count,
    this.decimalPlaces = 2,
  });
}

// 修改时间：2026-07-15  修改原因：远程采集表格/曲线只需加载最近
// 若干条，但最大值、最小值、平均值和记录数必须基于整次会话。
// 将展示行与累计统计一起返回，避免为了准确统计把百万级历史全部构建成 UI 对象。
class MonitorBoardHistoryResult {
  final List<ParsedData> data;
  final MonitorBoardStats? stats;

  const MonitorBoardHistoryResult({
    required this.data,
    this.stats,
  });
}

class MonitorBoardDataCard extends StatefulWidget {
  final String id;
  final String title;
  final String? subtitle;
  final bool online;
  final List<ParsedData> data;
  final MonitorBoardStats? stats;
  final Widget? actions;
  final Widget? trailing;
  final Widget? statusBanner;
  final Widget? content;
  final String? footer;
  final VoidCallback? onTap;
  final Future<MonitorBoardHistoryResult> Function()? loadHistory;
  final Object? historyVersion;
  final bool showChart;
  final bool receiving;
  final String? realtimeValueText;
  final double? realtimeValue;
  final int? realtimeDeviceCode;

  const MonitorBoardDataCard({
    super.key,
    required this.id,
    required this.title,
    this.subtitle,
    required this.online,
    required this.data,
    this.stats,
    this.actions,
    this.trailing,
    this.statusBanner,
    this.content,
    this.footer,
    this.onTap,
    this.loadHistory,
    this.historyVersion,
    this.showChart = true,
    this.receiving = false,
    this.realtimeValueText,
    this.realtimeValue,
    this.realtimeDeviceCode,
  });

  @override
  State<MonitorBoardDataCard> createState() => _MonitorBoardDataCardState();
}

class _MonitorBoardDataCardState extends State<MonitorBoardDataCard> {
  bool _collapsed = false;
  bool _chartExpanded = false;
  bool _loadingHistory = false;
  String? _historyError;
  List<ParsedData>? _loadedHistory;
  MonitorBoardStats? _loadedHistoryStats;
  final Map<String, ChartViewState> _chartStates = {};
  int _historyRequestId = 0;

  @override
  void initState() {
    super.initState();
    if (widget.showChart && widget.loadHistory != null) {
      _ensureHistoryLoaded();
    }
  }

  @override
  void didUpdateWidget(covariant MonitorBoardDataCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.historyVersion != oldWidget.historyVersion) {
      unawaited(_ensureHistoryLoaded(force: true));
    }
  }

  List<ParsedData> get _displayData {
    final history = _loadedHistory;
    final merged = <ParsedData>[
      if (history != null) ...history,
      ...widget.data,
    ];
    final seen = <String>{};
    final unique = <ParsedData>[];
    for (final item in merged) {
      final key =
          '${item.timestamp.microsecondsSinceEpoch}_${item.mtypeCode}_${item.dtypeCode}_${item.dValue}';
      if (seen.add(key)) unique.add(item);
    }
    unique.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return unique;
  }

  Future<void> _ensureHistoryLoaded({bool force = false}) async {
    if (widget.loadHistory == null || (!force && _loadedHistory != null)) {
      return;
    }
    final requestId = ++_historyRequestId;
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final result = await widget.loadHistory!();
      if (!mounted || requestId != _historyRequestId) return;
      setState(() {
        _loadedHistory = result.data;
        _loadedHistoryStats = result.stats;
      });
    } catch (e) {
      if (!mounted || requestId != _historyRequestId) return;
      setState(() => _historyError = e.toString());
    } finally {
      if (mounted && requestId == _historyRequestId) {
        setState(() => _loadingHistory = false);
      }
    }
  }

  DeviceGroupData? _buildGroup(List<ParsedData> data) {
    if (data.isEmpty) return null;
    final stats = DataStatistics();
    for (final item in data) {
      stats.add(item.dValue, item.nDecimalPlaces);
    }
    final override = widget.stats ?? _loadedHistoryStats;
    if (override != null && (override.count ?? data.length) > 0) {
      stats.count = override.count ?? stats.count;
      stats.min = override.min ?? stats.min;
      stats.max = override.max ?? stats.max;
      stats.nDecimalPlaces = override.decimalPlaces;
      if (override.avg != null && stats.count > 0) {
        stats.sum = override.avg! * stats.count;
      }
    }
    return DeviceGroupData(
      connectionId: data.last.connectionId,
      deviceGroupId: widget.id,
      data: data,
      stats: stats,
    );
  }

  List<LineGroupData> _buildLineGroups(List<ParsedData> data) {
    final groups = <String, LineGroupData>{};
    for (final item in data) {
      final key = '${item.connectionId}_${item.mtypeCode}_${item.dtypeCode}';
      groups.putIfAbsent(
        key,
        () => LineGroupData(
          lineGroupId: key,
          unitName: item.unitName,
          material: item.material,
        ),
      );
      groups[key]!.addData(item);
    }
    return groups.values.toList().reversed.toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    final data = _displayData;
    final group = _buildGroup(data);
    final latestData = data.isEmpty ? null : data.last;
    final realtimeText =
        widget.realtimeValueText ?? _formatRealtimeText(latestData);
    final realtimeColor = _resolveRealtimeColor(context, scheme, latestData);
    final isDesktop = isDesktopGridPlatform;
    final showCollapsedRealtime = _collapsed &&
        widget.receiving &&
        realtimeText != null &&
        realtimeText.trim().isNotEmpty;
    final fullscreenAction = DeviceGridFullscreenScope.maybeOf(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.surface.withValues(alpha: 0.4),
            (theme.brightness == Brightness.dark
                    ? scheme.surfaceContainerHighest
                    : scheme.secondaryContainer)
                .withValues(alpha: 0.2),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            onTap: widget.onTap,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _LiveDot(online: widget.online),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if ((widget.subtitle ?? '').isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (showCollapsedRealtime && !isDesktop) ...[
                          const SizedBox(height: 8),
                          _CollapsedRealtimeValue(
                            valueText: realtimeText,
                            color: realtimeColor,
                            label:
                                lang.translate('chart_detail.realtime_value'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (showCollapsedRealtime && isDesktop) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: Center(
                        child: _CollapsedRealtimeValue(
                          valueText: realtimeText,
                          color: realtimeColor,
                          label: lang.translate('chart_detail.realtime_value'),
                          desktopProminent: true,
                        ),
                      ),
                    ),
                  ],
                  if (widget.trailing != null) ...[
                    const SizedBox(width: 8),
                    widget.trailing!,
                  ],
                  // 修改时间：2026-07-12  修改原因：电脑端网格卡的全屏与折叠操作需在标题行右侧并排，全屏路由内没有 Scope，因此不会重复显示该按钮。
                  if (fullscreenAction != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: fullscreenAction.tooltip,
                      onPressed: fullscreenAction.onOpenFullscreen,
                      icon: Icon(Icons.open_in_full, color: scheme.primary),
                    ),
                  IconButton(
                    onPressed: () async {
                      final expanding = _collapsed;
                      if (expanding) await _ensureHistoryLoaded();
                      if (mounted) setState(() => _collapsed = !_collapsed);
                    },
                    icon: AnimatedRotation(
                      turns: _collapsed ? -0.5 : 0,
                      duration: const Duration(milliseconds: 300),
                      child: Icon(Icons.expand_less, color: scheme.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 240),
            crossFadeState: _collapsed
                ? CrossFadeState.showFirst
                : CrossFadeState.showSecond,
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              children: [
                if (widget.statusBanner != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: widget.statusBanner!,
                  ),
                ],
                if (widget.actions != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: widget.actions!,
                    ),
                  ),
                ],
                if (widget.content != null)
                  widget.content!
                else if (group == null)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        lang.translate('device_monitor.no_data'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else ...[
                  RealtimeDataWidget(device: group),
                  if (_loadingHistory) const LinearProgressIndicator(),
                  if (_historyError != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        _historyError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  // 修改时间：2026-07-10  修改原因：本地采集与远程采集历史记录需按配置字段
                  // 分别显示单位(name)和材料(material)，避免合并后无法辨认字段来源。
                  DataTableWidget(device: group, showMaterialColumn: true),
                  if (widget.showChart) ...[
                    _buildChartToggle(context, data.isNotEmpty),
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 240),
                      crossFadeState: _chartExpanded
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: const SizedBox.shrink(),
                      secondChild: Column(
                        children: _buildLineGroups(data)
                            .map(
                              (lineGroup) => _MonitorBoardLineChart(
                                lineGroup: lineGroup,
                                chartState: _chartStates.putIfAbsent(
                                  lineGroup.lineGroupId,
                                  () => ChartViewState(),
                                ),
                                onChartStateChanged: (state) {
                                  setState(() {
                                    _chartStates[lineGroup.lineGroupId] = state;
                                  });
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                ],
                if ((widget.footer ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.footer!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String? _formatRealtimeText(ParsedData? data) {
    if (data == null) return null;
    final valueText = data.strValue.trim().isNotEmpty
        ? data.strValue.trim()
        : data.dValue.toStringAsFixed(data.nDecimalPlaces.clamp(0, 6).toInt());
    final unit = formatUnitMaterial(data.unitName, data.material);
    return unit.isEmpty ? valueText : '$valueText $unit';
  }

  Color _resolveRealtimeColor(
    BuildContext context,
    ColorScheme scheme,
    ParsedData? latestData,
  ) {
    final value = widget.realtimeValue ?? latestData?.dValue;
    final deviceCode = widget.realtimeDeviceCode ?? latestData?.mtypeCode;
    if (value == null || deviceCode == null) return scheme.onSurface;
    try {
      final alarmConfig =
          context.watch<ConfigStorageProvider>().getAlarmConfig(deviceCode);
      return getAlarmColor(value, alarmConfig, scheme);
    } catch (_) {
      return scheme.onSurface;
    }
  }

  Widget _buildChartToggle(BuildContext context, bool hasData) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    return InkWell(
      onTap: !hasData
          ? null
          : () async {
              await _ensureHistoryLoaded();
              if (mounted) setState(() => _chartExpanded = !_chartExpanded);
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
              _chartExpanded
                  ? lang.translate('device_card.collapse_chart')
                  : lang.translate('device_card.view_chart'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: hasData ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: _chartExpanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 300),
              child: Icon(
                Icons.expand_more,
                color: hasData ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollapsedRealtimeValue extends StatelessWidget {
  final String valueText;
  final Color color;
  final String label;
  final bool desktopProminent;

  const _CollapsedRealtimeValue({
    required this.valueText,
    required this.color,
    required this.label,
    this.desktopProminent = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.read<DownloadLanguageProvider>();
    if (desktopProminent) {
      // 修改时间：2026-07-12  修改原因：电脑端卡片折叠后的主实时值也应跟随“布局设置”字号，避免展开与折叠状态大小不一致。
      final configuredSize = context
              .watch<UserConfigProvider?>()
              ?.getDesktopRealtimeFontSize()
              .toDouble() ??
          UserConfigProvider.defaultDesktopRealtimeFontSize.toDouble();
      return Tooltip(
        message: '$label: $valueText',
        child: Text(
          valueText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: color,
            fontSize: configuredSize * 0.86,
            fontWeight: FontWeight.w800,
            height: 1.05,
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        final labelText = label == 'chart_detail.realtime_value'
            ? lang.translate('chart_detail.realtime_value')
            : label;
        final valueStyle =
            (compact ? theme.textTheme.bodyMedium : theme.textTheme.titleSmall)
                ?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: compact ? 13 : 16,
        );
        return Tooltip(
          message: '$labelText: $valueText',
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withValues(alpha: 0.22)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 10,
                  vertical: compact ? 4 : 5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.show_chart,
                      size: compact ? 14 : 16,
                      color: color,
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 6),
                      Text(
                        '$labelText ',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else
                      const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        valueText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: valueStyle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LiveDot extends StatefulWidget {
  final bool online;

  const _LiveDot({required this.online});

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _scale = Tween<double>(begin: 0.9, end: 1.2).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = widget.online ? scheme.tertiary : scheme.onSurfaceVariant;
    return AnimatedBuilder(
      animation: _scale,
      builder: (context, child) => Transform.scale(
        scale: widget.online ? _scale.value : 1,
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: widget.online ? 0.5 : 0.2),
                blurRadius: widget.online ? 8 : 3,
                spreadRadius: widget.online ? 2 : 0,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonitorBoardLineChart extends StatefulWidget {
  final LineGroupData lineGroup;
  final ChartViewState chartState;
  final ValueChanged<ChartViewState> onChartStateChanged;

  const _MonitorBoardLineChart({
    required this.lineGroup,
    required this.chartState,
    required this.onChartStateChanged,
  });

  @override
  State<_MonitorBoardLineChart> createState() => _MonitorBoardLineChartState();
}

class _MonitorBoardLineChartState extends State<_MonitorBoardLineChart> {
  double _baseScale = 1.0;
  double _baseOffset = 0.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
              Expanded(
                child: Text(
                  widget.lineGroup.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${lang.translate('chart.latest')}${data.length}${lang.translate('table.records')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _MonitorBoardChartDetailPage(
                          lineGroup: widget.lineGroup,
                        ),
                      ),
                    ),
                    icon: Icon(Icons.fullscreen, color: scheme.primary),
                    tooltip: lang.translate('chart.fullscreen'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                lang.translate('chart.gesture_hint'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              ),
              TextButton.icon(
                onPressed: () => widget.onChartStateChanged(ChartViewState()),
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
          GestureDetector(
            onScaleStart: (_) {
              _baseScale = widget.chartState.scale;
              _baseOffset = widget.chartState.offset;
            },
            onScaleUpdate: (details) {
              final newScale = (_baseScale * details.scale).clamp(0.5, 5.0);
              final totalWidth = data.length * 10.0 * newScale;
              final viewWidth = MediaQuery.of(context).size.width - 100;
              final minOffset = math.min(
                0.0,
                math.max(-(totalWidth - viewWidth), -totalWidth),
              );
              final newOffset = (_baseOffset + details.focalPointDelta.dx)
                  .clamp(minOffset, 0.0);
              widget.onChartStateChanged(
                widget.chartState.copyWith(
                  scale: newScale,
                  offset: newOffset,
                ),
              );
            },
            child: _ChartBox(
              data: data,
              unit: widget.lineGroup.displayUnitName,
              chartState: widget.chartState,
            ),
          ),
          const SizedBox(height: 12),
          _TimeLabels(data: data),
        ],
      ),
    );
  }
}

class _MonitorBoardChartDetailPage extends StatelessWidget {
  final LineGroupData lineGroup;

  const _MonitorBoardChartDetailPage({required this.lineGroup});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final scheme = Theme.of(context).colorScheme;
    final stats = lineGroup.stats;
    final decimalPlaces = stats.nDecimalPlaces.clamp(0, 6).toInt();
    final latestData = lineGroup.latestData;
    final alarmConfig = latestData == null
        ? null
        : context
            .watch<ConfigStorageProvider>()
            .getAlarmConfig(latestData.mtypeCode);
    return Scaffold(
      appBar: AppBar(title: Text(lineGroup.displayName)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatsGrid(
            items: [
              _StatsItem(
                lang.translate('table.stat.max'),
                stats.count == 0 ? '-' : formatValue(stats.max, decimalPlaces),
                getAlarmColor(stats.max, alarmConfig, scheme),
              ),
              _StatsItem(
                lang.translate('table.stat.min'),
                stats.count == 0 ? '-' : formatValue(stats.min, decimalPlaces),
                getAlarmColor(stats.min, alarmConfig, scheme),
              ),
              _StatsItem(
                lang.translate('table.stat.avg'),
                stats.count == 0 ? '-' : formatValue(stats.avg, decimalPlaces),
                getAlarmColor(stats.avg, alarmConfig, scheme),
              ),
              _StatsItem(
                lang.translate('table.stat.total_records'),
                '${stats.count}',
                scheme.tertiary,
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 360,
            child: _ChartBox(
              data: lineGroup.data,
              unit: lineGroup.displayUnitName,
              chartState: ChartViewState(),
            ),
          ),
          const SizedBox(height: 12),
          _TimeLabels(data: lineGroup.data),
        ],
      ),
    );
  }
}

class _ChartBox extends StatelessWidget {
  final List<ParsedData> data;
  final String unit;
  final ChartViewState chartState;

  const _ChartBox({
    required this.data,
    required this.unit,
    required this.chartState,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      height: 220,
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
            unit,
            chartState: chartState,
            lineColor: scheme.primary,
            fillTopColor: scheme.primary.withValues(alpha: 0.3),
            gridColor: theme.dividerColor,
            pointColor: scheme.secondary,
            textColor: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _TimeLabels extends StatelessWidget {
  final List<ParsedData> data;

  const _TimeLabels({required this.data});

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.read<DownloadLanguageProvider>();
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

class _StatsItem {
  final String label;
  final String value;
  final Color color;

  const _StatsItem(this.label, this.value, this.color);
}

class _StatsGrid extends StatelessWidget {
  final List<_StatsItem> items;

  const _StatsGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // 修改时间：2026-07-15  修改原因：本地采集历史曲线放大页的最大值、
    // 最小值、平均值和记录数必须与卡片展开后的历史统计区使用同一布局，
    // 避免放大页仍显示旧的四宫格样式而让用户看不到本次修改。
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.3 : 0.6,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _buildItem(context, items[0])),
              Container(width: 1, height: 40, color: theme.dividerColor),
              Expanded(child: _buildItem(context, items[1])),
            ],
          ),
          Container(
            height: 1,
            color: theme.dividerColor,
            margin: const EdgeInsets.symmetric(vertical: 12),
          ),
          Row(
            children: [
              Expanded(child: _buildItem(context, items[2])),
              Container(width: 1, height: 40, color: theme.dividerColor),
              Expanded(child: _buildItem(context, items[3])),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, _StatsItem item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDesktop = isDesktopGridPlatform;
    return Column(
      children: [
        Text(
          item.label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Text(
            item.value,
            key: ValueKey(item.value),
            style: theme.textTheme.titleLarge?.copyWith(
              color: item.color,
              fontSize: isDesktop ? 26 : null,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
