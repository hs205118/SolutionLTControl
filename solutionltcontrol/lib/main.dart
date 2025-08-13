import 'package:flutter/material.dart';
import 'data/datasources/communication/mock_communication_datasource.dart';
import 'data/datasources/communication/socket_client_datasource.dart';
import 'services/communication/communication_manager.dart';
import 'services/communication/communication_type.dart';
import 'services/communication/communication_manager.dart';
import 'services/communication/parsers/protocol_parser.dart';
import 'services/data/data_processor.dart';
import 'services/data/data_storage.dart';
import 'services/data/data_pipeline.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final commManager = CommunicationManager();
  final parser = SimpleProtocolParser();
  final storage = MemoryDataStorage();
  final processor = SimpleDataProcessor(storage);

  final pipeline = DataPipeline(
    commManager: commManager,
    parser: parser,
    processor: processor,
  );

  pipeline.start();

  runApp(MyApp2());
}

class MyApp2 extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(body: Center(child: Text('Mock 数据源测试中，请看控制台输出'))),
    );
  }
}

/*
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'core/di/injection.dart';
import 'app.dart';

import 'data/datasources/communication/socket_client_datasource.dart';

void main() async {
  //Test
  final socketClient = SocketClientDataSource();
  final success = await socketClient.connect({
    'host': '127.0.0.1',
    'port': 8080,
  });

  WidgetsFlutterBinding.ensureInitialized();

  // 初始化依赖注入
  await configureDependencies();

  runApp(const MyApp());
}
*/
