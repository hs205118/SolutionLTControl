import 'package:flutter/material.dart';

class MonitorMetricItem {
  final String label;
  final String value;
  final bool emphasized;
  final bool compact;

  const MonitorMetricItem(
    this.label,
    this.value, {
    this.emphasized = false,
    this.compact = false,
  });
}

class MonitorMetricGrid extends StatelessWidget {
  final List<MonitorMetricItem> items;

  const MonitorMetricGrid({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 520 ? 3 : 2;
        const spacing = 8.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map(
                (item) => SizedBox(
                  width: itemWidth,
                  child: Container(
                    height: 64,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            colorScheme.outlineVariant.withValues(alpha: 0.8),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.value,
                          maxLines: item.compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: (item.compact
                                  ? Theme.of(context).textTheme.bodySmall
                                  : Theme.of(context).textTheme.bodyMedium)
                              ?.copyWith(
                            fontSize: item.compact ? 11 : null,
                            fontWeight: item.emphasized
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class MonitorDeviceSummaryCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool online;
  final IconData onlineIcon;
  final IconData offlineIcon;
  final List<MonitorMetricItem> metrics;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Widget? statusBanner;
  final Widget? actions;
  final String? footer;

  const MonitorDeviceSummaryCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.online,
    this.onlineIcon = Icons.sensors,
    this.offlineIcon = Icons.sensors_off,
    required this.metrics,
    this.onTap,
    this.trailing,
    this.statusBanner,
    this.actions,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: online ? Colors.green : Colors.grey,
                    child: Icon(
                      online ? onlineIcon : offlineIcon,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          softWrap: true,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                ],
              ),
              if (statusBanner != null) ...[
                const SizedBox(height: 12),
                statusBanner!,
              ],
              if (actions != null) ...[
                const SizedBox(height: 12),
                actions!,
              ],
              const SizedBox(height: 12),
              MonitorMetricGrid(items: metrics),
              if (footer != null && footer!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(footer!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
