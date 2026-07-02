import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:solutionltcontrol/platform/windows_window_channel.dart';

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
    final surface = theme.colorScheme.surface;
    final foreground = theme.colorScheme.onSurface;

    return Column(
      children: [
        Material(
          color: surface,
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => unawaited(
                      WindowsWindowChannel.startDragging().then(
                        (_) => _refreshMaximized(),
                      ),
                    ),
                    onDoubleTap: () async {
                      await WindowsWindowChannel.maximizeOrRestore();
                      await _refreshMaximized();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'SolutionLTControl',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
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
    final color = widget.isClose && _hovered ? Colors.white : null;
    final background =
        widget.isClose && _hovered ? const Color(0xFFE81123) : null;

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
            height: 44,
            color: background,
            child: Icon(widget.icon, size: 18, color: color),
          ),
        ),
      ),
    );
  }
}
