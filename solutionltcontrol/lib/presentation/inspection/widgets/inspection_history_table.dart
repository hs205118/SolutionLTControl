import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/download_language_provider.dart';

/// 巡检测试点历史数据统一展示模型。
class InspectionHistoryRow {
  final String id;
  final DateTime? timestamp;
  final String value;

  const InspectionHistoryRow({
    required this.id,
    required this.timestamp,
    required this.value,
  });
}

/// 巡检采集与巡检报告共用的历史记录表格。
class InspectionHistoryTable extends StatelessWidget {
  final List<InspectionHistoryRow> rows;
  final String unit;
  final String material;
  final Future<void> Function(InspectionHistoryRow row)? onDelete;
  final double maxBodyHeight;

  const InspectionHistoryTable({
    super.key,
    required this.rows,
    required this.unit,
    required this.material,
    this.onDelete,
    this.maxBodyHeight = 320,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    final displayRows = List<InspectionHistoryRow>.from(rows)
      ..sort((a, b) {
        if (a.timestamp == null && b.timestamp == null) return 0;
        if (a.timestamp == null) return 1;
        if (b.timestamp == null) return -1;
        return b.timestamp!.compareTo(a.timestamp!);
      });

    // 修改时间：2026-07-12  修改原因：巡检采集测试点、巡检报告列表和
    // 报告详情共用本地/远程历史记录风格的表格，避免三个入口继续使用不同的
    // Table/ListTile 布局，并通过固定最大高度保证大量数据不会撑高整个页面。
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: scheme.surfaceContainerHighest.withValues(
              alpha: theme.brightness == Brightness.dark ? 0.5 : 0.8,
            ),
            child: Row(
              children: [
                Icon(Icons.table_chart, color: scheme.primary, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    lang.translate('table.history'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${rows.length}${lang.translate('table.records')}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _Header(showAction: onDelete != null),
          if (displayRows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                lang.translate('data_collection.no_measurement_data'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxBodyHeight),
              child: ListView.builder(
                shrinkWrap: true,
                physics: const ClampingScrollPhysics(),
                itemCount: displayRows.length,
                itemBuilder: (context, index) {
                  final row = displayRows[index];
                  return _HistoryRow(
                    row: row,
                    unit: unit,
                    material: material,
                    isLatest: index == 0,
                    onDelete: onDelete,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final bool showAction;

  const _Header({required this.showAction});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.read<DownloadLanguageProvider>();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          _cell(lang.translate('table.header.time'), flex: 2),
          _cell(lang.translate('table.header.value')),
          _cell(lang.translate('table.header.unit')),
          _cell(lang.translate('table.header.material')),
          if (showAction)
            SizedBox(
              width: 46,
              child: Text(
                lang.translate('inspection.tp.table.action'),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(String text, {int flex = 1}) => Expanded(
        flex: flex,
        child: Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      );
}

class _HistoryRow extends StatelessWidget {
  final InspectionHistoryRow row;
  final String unit;
  final String material;
  final bool isLatest;
  final Future<void> Function(InspectionHistoryRow row)? onDelete;

  const _HistoryRow({
    required this.row,
    required this.unit,
    required this.material,
    required this.isLatest,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.read<DownloadLanguageProvider>();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: isLatest
            ? scheme.primary.withValues(alpha: 0.05)
            : Colors.transparent,
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.7),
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
                  _formatTime(row.timestamp),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isLatest ? scheme.primary : scheme.onSurface,
                    fontWeight: isLatest ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
                Text(
                  _formatDate(row.timestamp),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: scheme.onSurfaceVariant,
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
          _textCell(context, row.value, emphasize: true),
          _textCell(context, unit),
          _textCell(context, material),
          if (onDelete != null)
            SizedBox(
              width: 46,
              child: IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  size: 19,
                  color: Colors.red,
                ),
                tooltip: lang.translate('report.delete'),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                onPressed: () => onDelete!(row),
              ),
            ),
        ],
      ),
    );
  }

  Widget _textCell(
    BuildContext context,
    String text, {
    bool emphasize = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: emphasize ? scheme.onSurface : scheme.onSurfaceVariant,
              fontWeight: emphasize ? FontWeight.bold : FontWeight.normal,
            ),
      ),
    );
  }

  String _formatDate(DateTime? time) => time == null
      ? '--'
      : '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}';

  String _formatTime(DateTime? time) => time == null
      ? '--:--:--'
      : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
}
