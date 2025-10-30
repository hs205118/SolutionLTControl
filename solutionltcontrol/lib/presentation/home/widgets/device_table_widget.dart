import 'package:flutter/material.dart';

class DeviceTableWidget extends StatelessWidget {
  const DeviceTableWidget({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO: 使用真实设备数据
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: const Center(child: Text('设备实时数据表格')),
    );
  }
}
