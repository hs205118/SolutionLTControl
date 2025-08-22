import 'package:flutter/material.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/communication_type.dart';
import '../../../../services/communication/multi_comm_manager.dart';

class ScanNetworkWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanNetworkWidget({Key? key, required this.multi}) : super(key: key);

  @override
  State<ScanNetworkWidget> createState() => _ScanNetworkWidgetState();
}

class _ScanNetworkWidgetState extends State<ScanNetworkWidget> {
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _portController = TextEditingController();

  Future<void> _connect() async {
    final ip = _ipController.text.trim();
    final portStr = _portController.text.trim();

    if (ip.isEmpty || portStr.isEmpty) {
      _showMessage("请输入 IP 和端口");
      return;
    }

    final port = int.tryParse(portStr);
    if (port == null) {
      _showMessage("端口号必须是数字");
      return;
    }

    try {
      final newManager = GenericCommManager(
        type: CommunicationType.socketClient,
        config: {'ip': ip, 'port': port},
      );

      bool bSuccess = await widget.multi.addManager(newManager);
      if (bSuccess == false) {
        _showMessage("连接失败");
        return;
      }
      _showMessage("连接成功: $ip:$port");
    } catch (e) {
      _showMessage("连接失败: $e");
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("网络连接")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _ipController,
              decoration: const InputDecoration(
                labelText: "IP 地址",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _portController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "端口号",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: _connect, child: const Text("连接")),
          ],
        ),
      ),
    );
  }
}
