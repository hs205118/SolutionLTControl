import 'package:flutter/material.dart';

class ChartStatSummaryItem {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const ChartStatSummaryItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
}

/// 曲线放大页共用的统计摘要。
///
/// 最大值、最小值和平均值始终横向排列；记录数单独放在右上角，
/// 避免四项数据在窄屏上退化成 2 x 2 的宫格。
class ChartStatsSummary extends StatelessWidget {
  final List<ChartStatSummaryItem> items;
  final String recordCountLabel;
  final int recordCount;

  const ChartStatsSummary({
    super.key,
    required this.items,
    required this.recordCountLabel,
    required this.recordCount,
  });

  @override
  Widget build(BuildContext context) {
    assert(items.length == 3);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primaryContainer, scheme.secondaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.6)),
      ),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              key: const ValueKey('chart-record-count'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.format_list_numbered,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '$recordCountLabel $recordCount',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            key: const ValueKey('chart-stats-row'),
            children: [
              for (var index = 0; index < items.length; index++) ...[
                Expanded(child: _StatItem(item: items[index])),
                if (index < items.length - 1)
                  Container(
                    width: 1,
                    height: 58,
                    color: theme.dividerColor.withValues(alpha: 0.7),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final ChartStatSummaryItem item;

  const _StatItem({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(item.icon, color: item.color, size: 22),
        const SizedBox(height: 5),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Text(
            item.value,
            key: ValueKey('${item.label}-${item.value}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: item.color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          item.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: item.color.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }
}
