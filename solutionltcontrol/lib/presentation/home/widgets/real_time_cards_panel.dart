import 'package:flutter/material.dart';

// 假定你已有 SimpleDataProcessor & DataPoint 类型：
// processor.latestBySource: Map<String, List<DataPoint>>
// processor.getLatest(sourceId) -> List<DataPoint> (最新在末尾 or 你已有的约定)

class RealTimeCardsPanel extends StatelessWidget {
  final dynamic processor; // SimpleDataProcessor
  final VoidCallback? onClose;

  const RealTimeCardsPanel({Key? key, required this.processor, this.onClose})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final ids = processor.latestBySource.keys.toList();

    // ✅ 仅设置最小高度，不设置最大高度
    //    这样少量卡片时保持至少 150；卡片增多时会自动把区域“撑开”
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 150),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          if (ids.isEmpty) {
            return _empty();
          }
          // 宽屏用 Wrap 自动换行，竖屏用 Column 竖排
          return Padding(
            padding: const EdgeInsets.all(8.0),
            child: isWide
                ? _buildWrapGrid(context, constraints.maxWidth, ids)
                : _buildColumnList(context, ids),
          );
        },
      ),
    );
  }

  // 竖屏：竖排列表（不滚动），区域随内容增高
  Widget _buildColumnList(BuildContext context, List<String> ids) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final id in ids) ...[
          _buildDataCard(context, id),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  // 宽屏：Wrap 自动换行的“网格”，区域随内容增高
  Widget _buildWrapGrid(
    BuildContext context,
    double maxWidth,
    List<String> ids,
  ) {
    // 简单列数规则（你也可以换成自定义断点）
    int cols;
    if (maxWidth >= 1400) {
      cols = 4;
    } else if (maxWidth >= 1100) {
      cols = 3;
    } else if (maxWidth >= 700) {
      cols = 2;
    } else {
      cols = 1;
    }

    const double spacing = 12.0;
    final double itemWidth =
        (maxWidth - spacing * (cols - 1)) / cols; // 保证每行 cols 个，等宽

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: ids
          .map(
            (id) =>
                SizedBox(width: itemWidth, child: _buildDataCard(context, id)),
          )
          .toList(),
    );
  }

  Widget _buildDataCard(BuildContext context, String id) {
    final latest = processor.getLatest(id); // List<DataPoint>
    final hasData = latest.isNotEmpty;
    final value = hasData ? latest.last.value as num : null;
    final timeStr = hasData ? _fmtTime(latest.last.timestamp) : '--';

    // 颜色根据阈值可自定义
    final Color valueColor = (value != null && value >= 75)
        ? Colors.red
        : Theme.of(context).colorScheme.primary;

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SizedBox(
          height: 110, // 卡片自身高度（可按需调整）
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标题与操作
              Row(
                children: [
                  Expanded(
                    child: Text(
                      id,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onClose != null)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      tooltip: '关闭/折叠',
                      onPressed: onClose,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // 实时值
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: Text(
                      value != null ? value.toStringAsFixed(2) : '--',
                      key: ValueKey(value),
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: valueColor,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // 时间与单位
              Row(
                children: [
                  Text(
                    '时间: $timeStr',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                  ),
                  const Spacer(),
                  const Chip(
                    label: Text('单位：%'),
                    visualDensity: VisualDensity(horizontal: -4, vertical: -4),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Text('暂无实时数据', style: TextStyle(color: Colors.grey[600])),
    );
  }

  String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
    // 若你的时间是UTC，想转本地： dt.toLocal()
  }
}
