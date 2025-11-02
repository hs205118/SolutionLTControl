import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/repositories/alarm_config.dart';
import 'dart:math' as math;
import '../../../services/data/data_processor.dart';
import '../pages/table_detail_page.dart';

class DataTableWidget extends StatelessWidget {
  final DeviceGroupData device;
  static const int maxDisplayRows = 20; // 最多显示20条

  const DataTableWidget({super.key, required this.device});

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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      decoration: BoxDecoration(
        // ignore: deprecated_member_use
        color: scheme.surface.withOpacity(
          theme.brightness == Brightness.dark ? 0.6 : 1.0,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTableHeader(context, lang),
          _buildTableColumnHeaders(context, lang),
          _buildTableBody(context),
          _buildViewMoreButton(context, lang),
        ],
      ),
    );
  }

  Widget _buildTableHeader(
    BuildContext context,
    DownloadLanguageProvider lang,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceVariant.withOpacity(
          theme.brightness == Brightness.dark ? 0.5 : 0.8,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.table_chart, color: scheme.primary, size: 18),
              const SizedBox(width: 8),
              Text(
                lang.translate('table.history'),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${device.data.length}${lang.translate('table.records')}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // 全屏查看按钮
              IconButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => TableDetailPage(device: device),
                    ),
                  );
                },
                icon: Icon(Icons.open_in_full, color: scheme.primary, size: 18),
                tooltip: lang.translate('table.fullscreen'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTableColumnHeaders(
    BuildContext context,
    DownloadLanguageProvider lang,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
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
              lang.translate('table.header.time'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: 1,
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
        ],
      ),
    );
  }

  Widget _buildTableBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final displayCount = math.min(maxDisplayRows, device.data.length);
    final lang = context.read<DownloadLanguageProvider>();
    final configStorageProvider = context.watch<ConfigStorageProvider>();

    return Container(
      constraints: const BoxConstraints(maxHeight: 240),
      child: ListView.builder(
        shrinkWrap: true,
        physics: const ClampingScrollPhysics(),
        itemCount: displayCount,
        itemBuilder: (context, index) {
          final record = device.data[device.data.length - 1 - index];
          final isLatest = index == 0;

          // 查找对应的告警配置
          final config = configStorageProvider.getAlarmConfig(record.mtypeCode);
          final valueColor = _getAlarmColor(record.dValue, config, scheme);

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                          color: isLatest ? scheme.primary : scheme.onSurface,
                          fontWeight: isLatest
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                      if (isLatest)
                        Text(
                          lang.translate('table.latest'),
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
                    record.dValue.toStringAsFixed(record.nDecimalPlaces),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: valueColor,
                      fontWeight: isLatest || config != null
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    record.unitName,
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
    );
  }

  Widget _buildViewMoreButton(
    BuildContext context,
    DownloadLanguageProvider lang,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (device.data.length <= maxDisplayRows) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Center(
        child: TextButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TableDetailPage(device: device),
              ),
            );
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${lang.translate('table.view_all')} (${device.data.length - maxDisplayRows}${lang.translate('table.more_suffix')})',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.arrow_forward_ios, color: scheme.primary, size: 12),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDateTime(DateTime time) {
    return '${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
  }
}
