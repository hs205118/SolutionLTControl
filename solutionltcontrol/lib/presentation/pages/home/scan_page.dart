import 'package:flutter/material.dart';
import '../../../services/communication/generic_comm_manager.dart';
import '../../../services/communication/communication_type.dart';
import '../../../services/communication/multi_comm_manager.dart';

class CommPage extends StatefulWidget {
  final MultiCommManager multi;

  const CommPage({Key? key, required this.multi}) : super(key: key);

  @override
  State<CommPage> createState() => _CommPageState();
}

class _CommPageState extends State<CommPage> {
  int counter = 1;

  void _addNewManager() {
    final newId = String.fromCharCode(65 + counter); // A,B,C...
    final newManager = GenericCommManager(
      type: CommunicationType.mock,
      config: {'id': newId, 'interval': 1000},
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
