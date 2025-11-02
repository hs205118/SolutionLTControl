import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/repositories/alarm_config.dart';

import '../../../config/config_storage_provider.dart';
import '../../../services/data/data_processor.dart';

class RealtimeDataWidget extends StatelessWidget {
  final DeviceGroupData device;

  const RealtimeDataWidget({Key? key, required this.device}) : super(key: key);

  // 辅助方法：根据告警配置获取颜色
  Color _getAlarmColor(
    double value,
    AlarmConfig? config,
    ColorScheme scheme,
    ThemeData theme,
  ) {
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

  // 根据小数位数格式化数值
  String _formatValue(double value, int decimalPlaces) {
    return value.toStringAsFixed(decimalPlaces);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final vLast = device.data.isNotEmpty ? device.data.last : null;
    final lang = context.watch<DownloadLanguageProvider>();
    final configStorageProvider = context.watch<ConfigStorageProvider>();

    if (vLast == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text(
            lang.translate('device_monitor.no_data'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    // 查找对应的告警配置
    final config = configStorageProvider.getAlarmConfig(vLast.mtypeCode);
    final realtimeColor = _getAlarmColor(vLast.dValue, config, scheme, theme);
    final maxColor = _getAlarmColor(device.stats.max, config, scheme, theme);
    final minColor = _getAlarmColor(device.stats.min, config, scheme, theme);
    final avgColor = _getAlarmColor(device.stats.avg, config, scheme, theme);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 实时值 - 添加动画效果
          Center(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      lang.translate('chart_detail.realtime_value'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 实时刷新指示器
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
                  ],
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
                        _formatValue(vLast.dValue, vLast.nDecimalPlaces),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: realtimeColor,
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        vLast.unitName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: realtimeColor,
                          fontWeight: FontWeight.w600,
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

          const SizedBox(height: 20),

          // 统计信息网格 - 移除单位显示，添加动画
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
                        lang.translate('table.stat.max'),
                        _formatValue(device.stats.max, vLast.nDecimalPlaces),
                        maxColor,
                      ),
                    ),
                    Container(width: 1, height: 40, color: theme.dividerColor),
                    Expanded(
                      child: _buildStatItem(
                        context,
                        lang.translate('table.stat.min'),
                        _formatValue(device.stats.min, vLast.nDecimalPlaces),
                        minColor,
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
                        lang.translate('table.stat.avg'),
                        _formatValue(device.stats.avg, vLast.nDecimalPlaces),
                        avgColor,
                      ),
                    ),
                    Container(width: 1, height: 40, color: theme.dividerColor),
                    Expanded(
                      child: _buildStatItem(
                        context,
                        lang.translate('table.stat.total_records'),
                        device.stats.count.toString(),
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
    );
  }

  Widget _buildStatItem(
    BuildContext context,
    String label,
    String value,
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
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
  }
}
