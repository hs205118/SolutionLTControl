import 'package:flutter/material.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';

import '../../../services/data/data_processor.dart';

class RealtimeDataWidget extends StatelessWidget {
  final DeviceGroupData device;

  const RealtimeDataWidget({Key? key, required this.device}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final vLast = device.data.last;

    return Container(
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
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      vLast.dValue.toStringAsFixed(2),
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: scheme.onSurface,
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      vLast.unitName,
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

          // 统计信息网格 - 移除单位显示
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
                        device.stats.max.toStringAsFixed(2),
                        scheme.error,
                      ),
                    ),
                    Container(width: 1, height: 40, color: theme.dividerColor),
                    Expanded(
                      child: _buildStatItem(
                        context,
                        '最小值',
                        device.stats.min.toStringAsFixed(2),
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
                        device.stats.avg.toStringAsFixed(2),
                        scheme.secondary,
                      ),
                    ),
                    Container(width: 1, height: 40, color: theme.dividerColor),
                    Expanded(
                      child: _buildStatItem(
                        context,
                        '记录数',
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
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
