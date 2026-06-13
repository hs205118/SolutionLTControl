import 'package:flutter/material.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/scan_bluetooth_widget.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

class LocalConnectionMonitorTab extends StatelessWidget {
  final MultiCommManager multi;

  const LocalConnectionMonitorTab({super.key, required this.multi});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          color: Theme.of(context)
              .colorScheme
              .primaryContainer
              .withValues(alpha: 0.45),
          child: const Text(
            '本地连接复用现有蓝牙通信、协议解析、采集保存和同步上传流程。连接成功后，可在数据采集查看实时数据，在数据报告查看历史记录；登录后同步服务会将本地接收任务上传到服务器。',
          ),
        ),
        Expanded(child: ScanBluetoothWidget(multi: multi)),
      ],
    );
  }
}
