import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/user_config_provider.dart';

import 'device_card_fullscreen_page.dart';

const double _minCardWidth = 400;
const double _cardExtent = 440;
const double _gridSpacing = 12;

int suggestedDesktopGridColumns(int itemCount) {
  if (itemCount <= 1) return 1;
  if (itemCount == 2) return 2;
  if (itemCount == 3) return 3;
  if (itemCount == 4) return 2;
  return 3;
}

int resolveDesktopGridColumns({
  required int itemCount,
  required double availableWidth,
  required int selectedColumns,
}) {
  // 修改时间：2026-07-12  修改原因：用户在个人中心明确指定列数时必须严格分成该列数；最小卡片宽度仅用于自动模式。
  if (selectedColumns > 0) return selectedColumns.clamp(1, 4).toInt();
  final requested = suggestedDesktopGridColumns(itemCount);
  final widthLimited = math.max(1, (availableWidth / _minCardWidth).floor());
  return math.min(requested, math.min(4, widthLimited));
}

double resolveDesktopGridCardExtent({
  required int itemCount,
  required int columns,
  required double availableHeight,
  int selectedRows = 0,
}) {
  if (!availableHeight.isFinite || itemCount <= 0) return _cardExtent;
  if (selectedRows > 0) {
    // 修改时间：2026-07-12  修改原因：自定义行数表示“当前屏幕可见几行”，扣除网格内边距和行间距后均分高度。
    final rows = selectedRows.clamp(1, 4).toInt();
    final usableHeight =
        availableHeight - 16 - math.max(0, rows - 1) * _gridSpacing;
    return math.max(1, usableHeight / rows);
  }
  final rows = (itemCount / columns).ceil();
  if (rows > 2) return _cardExtent;
  final usableHeight =
      availableHeight - 16 - math.max(0, rows - 1) * _gridSpacing;
  return (usableHeight / rows).clamp(360.0, 620.0);
}

class AdaptiveDeviceGrid<T> extends StatefulWidget {
  final List<T> items;
  final String storageKey;
  final Widget Function(BuildContext context, T item, int index) cardBuilder;
  final Widget Function(BuildContext context, T item, int index)?
      fullscreenBuilder;
  final String Function(T item)? keyOf;

  const AdaptiveDeviceGrid({
    super.key,
    required this.items,
    required this.storageKey,
    required this.cardBuilder,
    this.fullscreenBuilder,
    this.keyOf,
  });

  @override
  State<AdaptiveDeviceGrid<T>> createState() => _AdaptiveDeviceGridState<T>();
}

class _AdaptiveDeviceGridState<T> extends State<AdaptiveDeviceGrid<T>> {
  // 修改时间：2026-07-12  修改原因：全屏路由与原网格不在同一重建树中，用修订通知让全屏卡片在采集数据到达时同步重建。
  final ValueNotifier<int> _itemsRevision = ValueNotifier<int>(0);

  @override
  void didUpdateWidget(covariant AdaptiveDeviceGrid<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 延后到当前帧构建完成再通知全屏路由，避免在父组件 build 期间标记另一条路由重建。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _itemsRevision.value++;
    });
  }

  @override
  void dispose() {
    _itemsRevision.dispose();
    super.dispose();
  }

  void _openFullscreen(T item, int index) {
    final openedKey = widget.keyOf?.call(item);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DeviceCardFullscreenPage(
          refreshListenable: _itemsRevision,
          cardBuilder: (fullscreenContext) {
            // 修改时间：2026-07-12  修改原因：每次刷新都从最新 items 中按稳定键重新取设备，避免全屏页持有打开瞬间的旧对象。
            if (widget.items.isEmpty) {
              return Center(
                child: Text(
                  Localizations.localeOf(fullscreenContext).languageCode == 'zh'
                      ? '设备已移除'
                      : 'Device removed',
                ),
              );
            }
            var latestIndex = index.clamp(0, widget.items.length - 1).toInt();
            if (openedKey != null && widget.keyOf != null) {
              final matchedIndex = widget.items.indexWhere(
                (candidate) => widget.keyOf!(candidate) == openedKey,
              );
              if (matchedIndex >= 0) latestIndex = matchedIndex;
            }
            final latestItem = widget.items[latestIndex];
            return (widget.fullscreenBuilder ?? widget.cardBuilder)(
              fullscreenContext,
              latestItem,
              latestIndex,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isChinese = Localizations.localeOf(context).languageCode == 'zh';
    final config = context.watch<UserConfigProvider?>();
    final selectedRows = config?.getDesktopGridRows() ?? 0;
    final selectedColumns = config?.getDesktopGridColumns() ?? 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final gridWidth = math.max(0.0, constraints.maxWidth - 24);
        final columns = resolveDesktopGridColumns(
          itemCount: widget.items.length,
          availableWidth: gridWidth,
          selectedColumns: selectedColumns,
        );
        final cardExtent = resolveDesktopGridCardExtent(
          itemCount: widget.items.length,
          columns: columns,
          availableHeight: constraints.maxHeight,
          selectedRows: selectedRows,
        );
        // 修改时间：2026-07-12  修改原因：主页顶部不再显示 Auto/1 col/2 col 选择器，网格直接使用个人中心的统一设置。
        return GridView.builder(
          key: PageStorageKey<String>(
            'desktop_device_grid_${widget.storageKey}',
          ),
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: _gridSpacing,
            crossAxisSpacing: _gridSpacing,
            mainAxisExtent: cardExtent,
          ),
          itemCount: widget.items.length,
          itemBuilder: (context, index) {
            final item = widget.items[index];
            final itemKey = widget.keyOf?.call(item) ?? index.toString();
            return KeyedSubtree(
              key: ValueKey<String>(itemKey),
              child: _DeviceGridCell(
                onOpenFullscreen: () => _openFullscreen(item, index),
                fullscreenTooltip: isChinese ? '全屏查看' : 'View fullscreen',
                child: widget.cardBuilder(context, item, index),
              ),
            );
          },
        );
      },
    );
  }
}

class _DeviceGridCell extends StatelessWidget {
  final Widget child;
  final VoidCallback onOpenFullscreen;
  final String fullscreenTooltip;

  const _DeviceGridCell({
    required this.child,
    required this.onOpenFullscreen,
    required this.fullscreenTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            SizedBox(
              height: 38,
              child: Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: fullscreenTooltip,
                  onPressed: onOpenFullscreen,
                  icon: const Icon(Icons.open_in_full, size: 19),
                ),
              ),
            ),
            Divider(height: 1, color: theme.dividerColor),
            Expanded(
              child: SingleChildScrollView(
                primary: false,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onDoubleTap: onOpenFullscreen,
                  child: SizedBox(
                    width: double.infinity,
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
