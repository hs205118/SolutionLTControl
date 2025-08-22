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

  void _addNewManager() {
    final newManager = GenericCommManager(
      type: CommunicationType.mock,
      config: {'interval': 1000},
    );

    widget.multi.addManager(newManager);

    setState(() {
      counter++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Multi Comm Manager")),
      body: ElevatedButton(
        onPressed: _addNewManager,
        child: Text("添加新 Manager"),
      ),
    );
  }
}
