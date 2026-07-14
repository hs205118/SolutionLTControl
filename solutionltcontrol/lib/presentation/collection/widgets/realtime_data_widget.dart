import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/core/utils/platform_utils.dart';

import '../../../config/config_storage_provider.dart';
import '../../../config/user_config_provider.dart';
import '../../../services/data/data_processor.dart';
import '../utils/display_utils.dart';

class RealtimeDataWidget extends StatelessWidget {
  final DeviceGroupData device;

  const RealtimeDataWidget({super.key, required this.device});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final vLast = device.data.isNotEmpty ? device.data.last : null;
    final lang = context.watch<DownloadLanguageProvider>();
    final configStorageProvider = context.watch<ConfigStorageProvider>();
    final isDesktop = isDesktopGridPlatform;
    // 修改时间：2026-07-12  修改原因：电脑端实时值字号由个人中心布局设置统一控制，监听 Provider 后点击加减按钮可立即更新已打开的卡片。
    final desktopFontSize = context
            .watch<UserConfigProvider?>()
            ?.getDesktopRealtimeFontSize()
            .toDouble() ??
        UserConfigProvider.defaultDesktopRealtimeFontSize.toDouble();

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
    final realtimeColor = getAlarmColor(vLast.dValue, config, scheme);
    final maxColor = getAlarmColor(device.stats.max, config, scheme);
    final minColor = getAlarmColor(device.stats.min, config, scheme);
    final avgColor = getAlarmColor(device.stats.avg, config, scheme);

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
                            color: scheme.tertiary.withValues(alpha: 0.5),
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
                  child: Column(
                    key: ValueKey(vLast.dValue),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        formatValue(vLast.dValue, vLast.nDecimalPlaces),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: realtimeColor,
                          fontSize: isDesktop ? desktopFontSize : 48,
                          fontWeight: FontWeight.bold,
                          height: 1.05,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // 修改时间：2026-07-13  修改原因：采集页和报告页的实时值需要独占一行，单位与材料改到下方单独一行。
                      Text(
                        formatUnitMaterial(vLast.unitName, vLast.material),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: realtimeColor,
                          fontSize: isDesktop ? desktopFontSize * 0.43 : null,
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
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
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
                    Expanded(
                      child: _buildStatItem(
                        context,
                        lang.translate('table.stat.max'),
                        formatValue(device.stats.max, vLast.nDecimalPlaces),
                        maxColor,
                      ),
                    ),
                    Container(width: 1, height: 40, color: theme.dividerColor),
                    Expanded(
                      child: _buildStatItem(
                        context,
                        lang.translate('table.stat.min'),
                        formatValue(device.stats.min, vLast.nDecimalPlaces),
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
                        formatValue(device.stats.avg, vLast.nDecimalPlaces),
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
    final isDesktop = isDesktopGridPlatform;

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
              fontSize: isDesktop ? 26 : null,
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
