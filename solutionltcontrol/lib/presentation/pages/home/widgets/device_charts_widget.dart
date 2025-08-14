import 'package:flutter/material.dart';

class DeviceChartsWidget extends StatelessWidget {
  const DeviceChartsWidget({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO: 每个设备一条图
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: 4, // TODO: 用真实设备数量
      itemBuilder: (context, index) {
        return Container(
          height: 200,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: const Center(child: Text('设备曲线图')),
        );
      },
    );
  }
}
