import 'package:flutter/material.dart';

class DeviceCardsWidget extends StatelessWidget {
  const DeviceCardsWidget({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO: 使用实际 device id 列表生成卡片
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 300,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.85,
      ),
      itemCount: 4, // TODO: 用真实设备数量
      itemBuilder: (context, index) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: const Center(child: Text('设备卡片')),
        );
      },
    );
  }
}
