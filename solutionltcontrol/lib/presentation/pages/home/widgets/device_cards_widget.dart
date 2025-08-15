import 'package:flutter/material.dart';
import '../../../../services/data/data_processor.dart';

class DeviceCardsOverlay {
  OverlayEntry? _overlayEntry;
  final SimpleDataProcessor processor;

  DeviceCardsOverlay({required this.processor});

  void show(BuildContext context) {
    if (_overlayEntry != null) return; // 防止重复添加

    _overlayEntry = OverlayEntry(
      builder: (context) {
        return _FullScreenCards(processor: processor, onClose: hide);
      },
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void hide() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }
}

class _FullScreenCards extends StatefulWidget {
  final SimpleDataProcessor processor;
  final VoidCallback onClose;

  const _FullScreenCards({required this.processor, required this.onClose});

  @override
  State<_FullScreenCards> createState() => _FullScreenCardsState();
}

class _FullScreenCardsState extends State<_FullScreenCards>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300),
    );

    _scale = Tween<double>(
      begin: 0.95,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _fade = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54, // 半透明背景
      child: SafeArea(
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            child: Container(
              color: Colors.white,
              child: Column(
                children: [
                  // 顶部工具栏
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '设备卡片区域 (全屏)',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close),
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                  Expanded(
                    child: GridView.builder(
                      padding: EdgeInsets.all(8),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.5,
                      ),
                      itemCount: widget.processor.latestBySource.keys.length,
                      itemBuilder: (context, index) {
                        return Card(
                          elevation: 4,
                          child: Center(
                            child: Text(
                              "123",
                              //widget.processor.latestBySource[index].,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
