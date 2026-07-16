import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/data/repositories/alarm_config.dart';
import 'dart:async';
import '../../../../services/data/data_processor.dart';
import '../utils/display_utils.dart';

class TableDetailPage extends StatefulWidget {
  final DeviceGroupData device;
  final bool showMaterialColumn;

  const TableDetailPage({
    super.key,
    required this.device,
    this.showMaterialColumn = false,
  });

  @override
  State<TableDetailPage> createState() => _TableDetailPageState();
}

class _TableDetailPageState extends State<TableDetailPage> {
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  String _sortBy = 'time'; // 'time', 'value_asc', 'value_desc'
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // 启动自动刷新
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {}); // 每秒刷新UI
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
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

  List<ParsedData> get _filteredAndSortedData {
    final device = _currentDevice;
    var data = device.data.toList();

    // 搜索过滤
    if (_searchQuery.isNotEmpty) {
      data = data.where((item) {
        return item.dValue.toString().contains(_searchQuery) ||
            _formatDateTime(item.timestamp).contains(_searchQuery);
      }).toList();
    }

    // 排序
    switch (_sortBy) {
      case 'time':
        data.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        break;
      case 'value_asc':
        data.sort((a, b) => a.dValue.compareTo(b.dValue));
        break;
      case 'value_desc':
        data.sort((a, b) => b.dValue.compareTo(a.dValue));
        break;
    }

    return data;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final device = _currentDevice;
    final vLast =
        device.data.isNotEmpty ? device.data.last : widget.device.data.last;
    final filteredData = _filteredAndSortedData;
    final lang = context.watch<DownloadLanguageProvider>();
    final configStorageProvider = context.watch<ConfigStorageProvider>();
    final alarmConfig = configStorageProvider.getAlarmConfig(vLast.mtypeCode);
    final realtimeColor = getAlarmColor(vLast.dValue, alarmConfig, scheme);
    final maxColor = getAlarmColor(device.stats.max, alarmConfig, scheme);
    final minColor = getAlarmColor(device.stats.min, alarmConfig, scheme);
    final avgColor = getAlarmColor(device.stats.avg, alarmConfig, scheme);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vLast.deviceName),
            Text(
              '${vLast.material} - ${lang.translate('table.history')}',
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
                          color: scheme.tertiary.withValues(alpha: 0.5),
                          blurRadius: 4,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    lang.translate('table.realtime'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 排序菜单
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            onSelected: (value) {
              setState(() {
                _sortBy = value;
              });
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'time',
                child: Row(
                  children: [
                    Icon(
                      _sortBy == 'time' ? Icons.check : Icons.access_time,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(lang.translate('table.sort.time')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'value_asc',
                child: Row(
                  children: [
                    Icon(
                      _sortBy == 'value_asc' ? Icons.check : Icons.arrow_upward,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(lang.translate('table.sort.value_asc')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'value_desc',
                child: Row(
                  children: [
                    Icon(
                      _sortBy == 'value_desc'
                          ? Icons.check
                          : Icons.arrow_downward,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(lang.translate('table.sort.value_desc')),
                  ],
                ),
              ),
            ],
          ),
          // 滚动到顶部
          IconButton(
            onPressed: () {
              _scrollController.animateTo(
                0,
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOut,
              );
            },
            icon: const Icon(Icons.vertical_align_top),
            tooltip: lang.translate('table.back_to_top'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 统计信息卡片 - 添加动画
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [scheme.primaryContainer, scheme.secondaryContainer],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: theme.shadowColor.withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatItem(
                      context,
                      lang.translate('chart_detail.realtime_value'),
                      vLast.dValue.toStringAsFixed(vLast.nDecimalPlaces),
                      Icons.sensors,
                      realtimeColor,
                      alarmConfig,
                      null,
                    ),
                    _buildStatItem(
                      context,
                      lang.translate('table.stat.max'),
                      device.stats.max.toStringAsFixed(vLast.nDecimalPlaces),
                      Icons.trending_up,
                      maxColor,
                      alarmConfig,
                      device.stats.max,
                    ),
                    _buildStatItem(
                      context,
                      lang.translate('table.stat.min'),
                      device.stats.min.toStringAsFixed(vLast.nDecimalPlaces),
                      Icons.trending_down,
                      minColor,
                      alarmConfig,
                      device.stats.min,
                    ),
                    _buildStatItem(
                      context,
                      lang.translate('table.stat.avg'),
                      device.stats.avg.toStringAsFixed(vLast.nDecimalPlaces),
                      Icons.show_chart,
                      avgColor,
                      alarmConfig,
                      device.stats.avg,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 搜索栏
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
              decoration: InputDecoration(
                hintText: lang.translate('table.search_hint'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          setState(() {
                            _searchQuery = '';
                          });
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor:
                    scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 结果统计
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    _searchQuery.isEmpty
                        ? '${lang.translate('table.show_all')} ${filteredData.length} ${lang.translate('table.records')}'
                        : '${lang.translate('table.found')} ${filteredData.length} ${lang.translate('table.match_records')}',
                    key: ValueKey('${filteredData.length}-$_searchQuery'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  _getSortLabel(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // 表格
          Expanded(
            child: filteredData.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 64,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          lang.translate('table.no_match'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                : _buildDataTable(context, filteredData, device),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    BuildContext context,
    String label,
    String value,
    IconData icon,
    Color valueColor,
    AlarmConfig? config,
    double? statValue,
  ) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Icon(icon, color: valueColor, size: 24),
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
              color: valueColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: valueColor.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }

  Widget _buildDataTable(
    BuildContext context,
    List<ParsedData> data,
    DeviceGroupData device,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.read<DownloadLanguageProvider>();

    final configStorageProvider = context.watch<ConfigStorageProvider>();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        children: [
          // 表头
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 1,
                  child: Text(
                    '#',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    lang.translate('table.header.time'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    lang.translate('table.header.value'),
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
                    lang.translate('table.header.unit'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                if (widget.showMaterialColumn)
                  Expanded(
                    flex: 1,
                    child: Text(
                      lang.translate('table.header.material'),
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
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              itemCount: data.length,
              itemBuilder: (context, index) {
                final record = data[index];
                final isEven = index % 2 == 0;
                final isMax = record.dValue == device.stats.max;
                final isMin = record.dValue == device.stats.min;

                // 查找对应的告警配置
                final alarmConfig = configStorageProvider.getAlarmConfig(
                  record.mtypeCode,
                );
                final valueColor = getAlarmColor(
                  record.dValue,
                  alarmConfig,
                  scheme,
                );

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: isEven
                        ? Colors.transparent
                        : scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                    border: Border(
                      bottom: BorderSide(
                        color: theme.dividerColor.withValues(alpha: 0.5),
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 1,
                        child: Text(
                          '${index + 1}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          _formatDateTime(record.timestamp),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isMax
                                ? scheme.errorContainer
                                : isMin
                                    ? scheme.primaryContainer
                                    : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            record.dValue.toStringAsFixed(
                              record.nDecimalPlaces,
                            ),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: valueColor,
                              fontWeight:
                                  (isMax || isMin || alarmConfig != null)
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Text(
                          widget.showMaterialColumn
                              ? record.unitName
                              : formatUnitMaterial(
                                  record.unitName,
                                  record.material,
                                ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (widget.showMaterialColumn)
                        Expanded(
                          flex: 1,
                          child: Text(
                            record.material,
                            style: theme.textTheme.bodySmall?.copyWith(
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
        ],
      ),
    );
  }

  String _getSortLabel() {
    final lang = context.read<DownloadLanguageProvider>();
    switch (_sortBy) {
      case 'time':
        return lang.translate('table.sort.time');
      case 'value_asc':
        return lang.translate('table.sort.value_asc');
      case 'value_desc':
        return lang.translate('table.sort.value_desc');
      default:
        return '';
    }
  }

  String _formatDateTime(DateTime time) {
    return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
  }
}
