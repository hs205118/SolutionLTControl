import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

/// 一个由旋转和缩放的方块组成的炫酷加载动画。
class CoolerLoadingAnimation extends StatefulWidget {
  final double size;
  final Color color;

  const CoolerLoadingAnimation({
    super.key,
    this.size = 150.0,
    this.color = Colors.white,
  });

  @override
  State<CoolerLoadingAnimation> createState() => _CoolerLoadingAnimationState();
}

class _CoolerLoadingAnimationState extends State<CoolerLoadingAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: List.generate(4, (index) {
              // 每个方块的基础旋转角度
              final double baseAngle = (index * 90.0) * (3.1415926535 / 180.0);
              // 整体旋转动画
              final double rotationValue = _controller.value * 2 * 3.1415926535;

              // 为每个方块创建交错的弹性缩放动画
              final intervalStart = index * 0.1;
              final intervalEnd = intervalStart + 0.6;
              final curve = CurvedAnimation(
                parent: _controller,
                curve: Interval(
                  intervalStart,
                  intervalEnd,
                  curve: Curves.elasticOut,
                ),
              );
              // 缩放值从 1.0 -> 0.5 -> 1.0
              final scale = 1.0 - (curve.value * 0.5);

              return Transform.rotate(
                angle: baseAngle + rotationValue,
                child: Transform.translate(
                  // 将方块向外平移
                  offset: Offset(0, -widget.size / 3.5),
                  child: Transform.scale(
                    scale: scale,
                    child: Container(
                      width: widget.size / 4,
                      height: widget.size / 4,
                      decoration: BoxDecoration(
                        color: widget.color.withOpacity(0.8),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: widget.color.withOpacity(0.3),
                            blurRadius: 10,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
