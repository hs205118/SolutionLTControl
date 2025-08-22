import 'package:flutter/material.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/communication_type.dart';
import '../../../../services/communication/multi_comm_manager.dart';

class ScanMocWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanMocWidget({Key? key, required this.multi}) : super(key: key);

  @override
  State<ScanMocWidget> createState() => _ScanMocWidgetState();
}

class _ScanMocWidgetState extends State<ScanMocWidget> {
  int counter = 1;

  Future<void> _addNewManager() async {
    final newManager = GenericCommManager(
      type: CommunicationType.mock,
      config: {'interval': 1000},
    );

    await widget.multi.addManager(newManager);
    _showMessage("添加模拟设备 $counter");
    setState(() {
      counter++;
    });
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("模拟数据")),
      body: ElevatedButton(onPressed: _addNewManager, child: Text("模拟一个设备")),
    );
  }
}
