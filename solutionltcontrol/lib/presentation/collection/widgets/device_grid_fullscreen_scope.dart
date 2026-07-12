import 'package:flutter/material.dart';

/// 向电脑端采集卡片标题行提供全屏操作，避免网格外层再单独占用一行。
class DeviceGridFullscreenScope extends InheritedWidget {
  final VoidCallback onOpenFullscreen;
  final String tooltip;

  const DeviceGridFullscreenScope({
    super.key,
    required this.onOpenFullscreen,
    required this.tooltip,
    required super.child,
  });

  static DeviceGridFullscreenScope? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<DeviceGridFullscreenScope>();
  }

  @override
  bool updateShouldNotify(DeviceGridFullscreenScope oldWidget) {
    return onOpenFullscreen != oldWidget.onOpenFullscreen ||
        tooltip != oldWidget.tooltip;
  }
}
