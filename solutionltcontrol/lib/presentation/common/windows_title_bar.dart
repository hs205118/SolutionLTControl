import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:solutionltcontrol/platform/windows_window_channel.dart';

const String kWindowsTitleBarLogoAsset = 'assets/images/app_logo.png';

class WindowsTitleBarTabItem {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const WindowsTitleBarTabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
}

class WindowsTitleBarMenuData {
  final String title;
  final String? logoAsset;
  final List<WindowsTitleBarTabItem> tabs;

  const WindowsTitleBarMenuData({
    required this.title,
    required this.tabs,
    this.logoAsset = kWindowsTitleBarLogoAsset,
  });
}

class WindowsTitleBarMenuRegistry {
  static final ValueNotifier<WindowsTitleBarMenuData?> menu =
      ValueNotifier<WindowsTitleBarMenuData?>(null);

  static void show(WindowsTitleBarMenuData data) {
    menu.value = data;
  }

  static void clear() {
    menu.value = null;
  }
}

class WindowsTitleBarFrame extends StatefulWidget {
  final Widget child;

  const WindowsTitleBarFrame({super.key, required this.child});

  @override
  State<WindowsTitleBarFrame> createState() => _WindowsTitleBarFrameState();
}

class _WindowsTitleBarFrameState extends State<WindowsTitleBarFrame> {
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshMaximized());
  }

  Future<void> _refreshMaximized() async {
    final value = await WindowsWindowChannel.isMaximized();
    if (mounted) {
      setState(() => _isMaximized = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows) return widget.child;

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final surface = Color.alphaBlend(
      colorScheme.primary.withValues(alpha: 0.025),
      colorScheme.surface,
    );

    return Column(
      children: [
        Material(
          color: surface,
          child: SizedBox(
            height: 50,
            child: Row(
              children: [
                Expanded(
                  child: _TitleBarMoveRegion(
                    onRefreshMaximized: _refreshMaximized,
                    child: Row(
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 218,
                            maxWidth: 270,
                          ),
                          child:
                              ValueListenableBuilder<WindowsTitleBarMenuData?>(
                            valueListenable: WindowsTitleBarMenuRegistry.menu,
                            builder: (context, menu, _) {
                              return _TitleIdentity(
                                title: menu?.title ?? 'SolutionLTControl',
                                logoAsset: menu?.logoAsset,
                              );
                            },
                          ),
                        ),
                        _TitleBarSeparator(colorScheme: colorScheme),
                        Expanded(
                          child:
                              ValueListenableBuilder<WindowsTitleBarMenuData?>(
                            valueListenable: WindowsTitleBarMenuRegistry.menu,
                            builder: (context, menu, _) {
                              if (menu == null || menu.tabs.length < 2) {
                                return const SizedBox.expand();
                              }
                              return _WindowsTitleTabs(items: menu.tabs);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                    ),
                  ),
                ),
                _WindowButton(
                  icon: Icons.remove,
                  tooltip: 'Minimize',
                  onPressed: () => unawaited(WindowsWindowChannel.minimize()),
                ),
                _WindowButton(
                  icon: _isMaximized
                      ? Icons.filter_none_rounded
                      : Icons.crop_square_rounded,
                  tooltip: _isMaximized ? 'Restore' : 'Maximize',
                  onPressed: () async {
                    await WindowsWindowChannel.maximizeOrRestore();
                    await _refreshMaximized();
                  },
                ),
                _WindowButton(
                  icon: Icons.close,
                  tooltip: 'Close',
                  isClose: true,
                  onPressed: () => unawaited(WindowsWindowChannel.close()),
                ),
              ],
            ),
          ),
        ),
        Divider(
          height: 1,
          thickness: 1,
          color: theme.colorScheme.outline.withValues(alpha: 0.18),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}

class _TitleBarMoveRegion extends StatefulWidget {
  final Widget child;
  final Future<void> Function() onRefreshMaximized;

  const _TitleBarMoveRegion({
    required this.child,
    required this.onRefreshMaximized,
  });

  @override
  State<_TitleBarMoveRegion> createState() => _TitleBarMoveRegionState();
}

class _TitleBarMoveRegionState extends State<_TitleBarMoveRegion> {
  Offset? _pointerDownPosition;
  bool _dragStarted = false;

  void _handlePointerDown(PointerDownEvent event) {
    _pointerDownPosition = event.position;
    _dragStarted = false;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final downPosition = _pointerDownPosition;
    if (_dragStarted ||
        downPosition == null ||
        event.buttons & kPrimaryMouseButton == 0) {
      return;
    }
    if ((event.position - downPosition).distance < 2) return;

    _dragStarted = true;
    unawaited(
      WindowsWindowChannel.startDragging().then(
        (_) => widget.onRefreshMaximized(),
      ),
    );
  }

  void _resetPointer(PointerEvent event) {
    _pointerDownPosition = null;
    _dragStarted = false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _resetPointer,
      onPointerCancel: _resetPointer,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: () async {
          await WindowsWindowChannel.maximizeOrRestore();
          await widget.onRefreshMaximized();
        },
        child: widget.child,
      ),
    );
  }
}

class _TitleBarSeparator extends StatelessWidget {
  final ColorScheme colorScheme;

  const _TitleBarSeparator({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 22,
      margin: const EdgeInsets.only(right: 8),
      color: colorScheme.outline.withValues(alpha: 0.18),
    );
  }
}

class _TitleIdentity extends StatelessWidget {
  final String title;
  final String? logoAsset;

  const _TitleIdentity({
    required this.title,
    required this.logoAsset,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(left: 14, right: 14),
      child: Row(
        children: [
          _TitleBarLogo(assetPath: logoAsset),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleBarLogo extends StatelessWidget {
  final String? assetPath;

  const _TitleBarLogo({required this.assetPath});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          colorScheme.primary.withValues(alpha: 0.10),
          colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: assetPath == null
          ? _FallbackLogo(colorScheme: colorScheme)
          : FutureBuilder<bool>(
              future: _assetExists(context, assetPath!),
              builder: (context, snapshot) {
                if (snapshot.data == true) {
                  return Padding(
                    padding: const EdgeInsets.all(2),
                    child: Image.asset(assetPath!, fit: BoxFit.contain),
                  );
                }
                return _FallbackLogo(colorScheme: colorScheme);
              },
            ),
    );
  }

  Future<bool> _assetExists(BuildContext context, String assetPath) async {
    final manifest = await AssetManifest.loadFromAssetBundle(
      DefaultAssetBundle.of(context),
    );
    return manifest.listAssets().contains(assetPath);
  }
}

class _FallbackLogo extends StatelessWidget {
  final ColorScheme colorScheme;

  const _FallbackLogo({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.sensors_rounded,
      size: 17,
      color: colorScheme.primary,
    );
  }
}

class _WindowsTitleTabs extends StatelessWidget {
  final List<WindowsTitleBarTabItem> items;

  const _WindowsTitleTabs({required this.items});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: _TitleTabButton(item: item),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitleTabButton extends StatefulWidget {
  final WindowsTitleBarTabItem item;

  const _TitleTabButton({required this.item});

  @override
  State<_TitleTabButton> createState() => _TitleTabButtonState();
}

class _TitleTabButtonState extends State<_TitleTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final selected = widget.item.selected;
    final foreground = selected ? colorScheme.primary : colorScheme.onSurface;
    final background = _hovered
        ? colorScheme.onSurface.withValues(alpha: 0.055)
        : Colors.transparent;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.item.label,
        waitDuration: const Duration(milliseconds: 450),
        child: InkWell(
          onTap: widget.item.onTap,
          borderRadius: BorderRadius.circular(6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            height: 42,
            constraints: const BoxConstraints(minWidth: 88, maxWidth: 132),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.item.icon, size: 18, color: foreground),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          widget.item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: foreground,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 130),
                  width: selected ? 28 : 0,
                  height: 2,
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final bool isClose;
  final VoidCallback onPressed;

  const _WindowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isClose = false,
  });

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color =
        widget.isClose && _hovered ? Colors.white : colorScheme.onSurface;
    final background = widget.isClose && _hovered
        ? const Color(0xFFE81123)
        : _hovered
            ? colorScheme.onSurface.withValues(alpha: 0.06)
            : Colors.transparent;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: InkWell(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 46,
            height: 50,
            color: background,
            child: Icon(widget.icon, size: 18, color: color),
          ),
        ),
      ),
    );
  }
}
