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

/// 巡检采集与巡检报告共用的测试点数据表格。
class InspectionHistoryTable extends StatefulWidget {
  final String pointName;
  final String deviceName;
  final List<InspectionHistoryRow> rows;
  final String unit;
  final String material;
  final Future<void> Function(InspectionHistoryRow row)? onDelete;
  final double maxBodyHeight;
  final bool initiallyExpanded;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;
  final Widget? toolbar;

  const InspectionHistoryTable({
    super.key,
    required this.pointName,
    required this.deviceName,
    required this.rows,
    required this.unit,
    required this.material,
    this.onDelete,
    this.maxBodyHeight = 320,
    this.initiallyExpanded = false,
    this.expanded,
    this.onExpansionChanged,
    this.toolbar,
  });

  @override
  State<InspectionHistoryTable> createState() => _InspectionHistoryTableState();
}

class _InspectionHistoryTableState extends State<InspectionHistoryTable> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.expanded ?? widget.initiallyExpanded;
  }

  bool get _isExpanded => widget.expanded ?? _expanded;

  void _toggleExpanded() {
    final next = !_isExpanded;
    if (widget.expanded == null) {
      setState(() => _expanded = next);
    }
    widget.onExpansionChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    final displayRows = List<InspectionHistoryRow>.from(widget.rows)
      ..sort((a, b) {
        if (a.timestamp == null && b.timestamp == null) return 0;
        if (a.timestamp == null) return 1;
        if (b.timestamp == null) return -1;
        return b.timestamp!.compareTo(a.timestamp!);
      });

    // 修改时间：2026-07-12  修改原因：按用户要求将测试点、设备名称、
    // 数据条数和折叠按钮直接放入原灰色“历史记录”区域，由该共用
    // 组件统一管理展开状态，避免数据报告和巡检采集出现两层折叠标题。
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
          Material(
            color: scheme.surfaceContainerHighest.withValues(
              alpha: theme.brightness == Brightness.dark ? 0.5 : 0.8,
            ),
            child: InkWell(
              onTap: _toggleExpanded,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Icon(Icons.location_on, color: scheme.primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.pointName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (widget.deviceName.isNotEmpty)
                            Text(
                              widget.deviceName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${widget.rows.length}${lang.translate('table.records')}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _isExpanded ? Icons.expand_less : Icons.expand_more,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isExpanded && widget.toolbar != null) widget.toolbar!,
          if (_isExpanded) _Header(showAction: widget.onDelete != null),
          if (_isExpanded && displayRows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                lang.translate('data_collection.no_measurement_data'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else if (_isExpanded)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: widget.maxBodyHeight),
              child: ListView.builder(
                shrinkWrap: true,
                physics: const ClampingScrollPhysics(),
                itemCount: displayRows.length,
                itemBuilder: (context, index) {
                  final row = displayRows[index];
                  return _HistoryRow(
                    row: row,
                    unit: widget.unit,
                    material: widget.material,
                    isLatest: index == 0,
                    onDelete: widget.onDelete,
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
