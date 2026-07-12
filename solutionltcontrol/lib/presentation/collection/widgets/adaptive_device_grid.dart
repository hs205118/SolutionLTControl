import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_card_fullscreen_page.dart';

const double _minCardWidth = 400;
const double _cardExtent = 440;
const double _gridSpacing = 12;
const double _gridChromeHeight = 76;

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
  final requested = selectedColumns == 0
      ? suggestedDesktopGridColumns(itemCount)
      : selectedColumns.clamp(1, 4);
  final widthLimited = math.max(1, (availableWidth / _minCardWidth).floor());
  return math.min(requested, math.min(4, widthLimited));
}

double resolveDesktopGridCardExtent({
  required int itemCount,
  required int columns,
  required double availableHeight,
}) {
  if (!availableHeight.isFinite || itemCount <= 0) return _cardExtent;
  final rows = (itemCount / columns).ceil();
  if (rows > 2) return _cardExtent;
  final usableHeight = availableHeight -
      _gridChromeHeight -
      math.max(0, rows - 1) * _gridSpacing;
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
  int _selectedColumns = 0;

  String get _preferenceKey => 'desktop_grid_columns_${widget.storageKey}';

  @override
  void initState() {
    super.initState();
    _loadSelectedColumns();
  }

  @override
  void didUpdateWidget(covariant AdaptiveDeviceGrid<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storageKey != widget.storageKey) {
      _selectedColumns = 0;
      _loadSelectedColumns();
    }
  }

  Future<void> _loadSelectedColumns() async {
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getInt(_preferenceKey) ?? 0;
    if (!mounted || value < 0 || value > 4) return;
    setState(() => _selectedColumns = value);
  }

  Future<void> _setSelectedColumns(int value) async {
    if (_selectedColumns == value) return;
    setState(() => _selectedColumns = value);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_preferenceKey, value);
  }

  void _openFullscreen(T item, int index) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DeviceCardFullscreenPage(
          cardBuilder: (fullscreenContext) =>
              (widget.fullscreenBuilder ?? widget.cardBuilder)(
            fullscreenContext,
            item,
            index,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isChinese = Localizations.localeOf(context).languageCode == 'zh';
    return LayoutBuilder(
      builder: (context, constraints) {
        final gridWidth = math.max(0.0, constraints.maxWidth - 24);
        final columns = resolveDesktopGridColumns(
          itemCount: widget.items.length,
          availableWidth: gridWidth,
          selectedColumns: _selectedColumns,
        );
        final cardExtent = resolveDesktopGridCardExtent(
          itemCount: widget.items.length,
          columns: columns,
          availableHeight: constraints.maxHeight,
        );
        return Column(
          children: [
            _GridLayoutSelector(
              selectedColumns: _selectedColumns,
              onChanged: _setSelectedColumns,
              isChinese: isChinese,
            ),
            Expanded(
              child: GridView.builder(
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
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GridLayoutSelector extends StatelessWidget {
  final int selectedColumns;
  final ValueChanged<int> onChanged;
  final bool isChinese;

  const _GridLayoutSelector({
    required this.selectedColumns,
    required this.onChanged,
    required this.isChinese,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Icon(Icons.grid_view_rounded, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            Text(isChinese ? '布局' : 'Layout'),
            const SizedBox(width: 12),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 0, label: Text(isChinese ? '自动' : 'Auto')),
                for (var count = 1; count <= 4; count++)
                  ButtonSegment(
                    value: count,
                    label: Text(isChinese ? '$count列' : '$count col'),
                  ),
              ],
              selected: {selectedColumns},
              onSelectionChanged: (selection) => onChanged(selection.first),
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
      ),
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
