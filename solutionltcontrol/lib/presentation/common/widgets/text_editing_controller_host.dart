import 'package:flutter/material.dart';

/// Owns a [TextEditingController] for exactly as long as this widget remains
/// mounted.
///
/// This is useful for dialog routes: the Future returned by `showDialog` can
/// complete before the route's exit animation has removed its widgets. A
/// controller created by the caller must therefore not be disposed as soon as
/// that Future completes.
class TextEditingControllerHost extends StatefulWidget {
  final String? initialText;
  final Widget Function(
    BuildContext context,
    TextEditingController controller,
  ) builder;

  const TextEditingControllerHost({
    super.key,
    this.initialText,
    required this.builder,
  });

  @override
  State<TextEditingControllerHost> createState() =>
      _TextEditingControllerHostState();
}

class _TextEditingControllerHostState extends State<TextEditingControllerHost> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
