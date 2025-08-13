import 'package:flutter/material.dart';
import 'data/datasources/communication/mock_communication_datasource.dart';
import 'data/datasources/communication/socket_client_datasource.dart';
import 'services/communication/communication_manager.dart';
import 'services/communication/communication_type.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final mockDataSource = CommunicationManager();
  // 选择通信方式（true 表示使用 Mock 数据）
  mockDataSource.init(CommunicationType.mock);
  // 模拟连接
  bool connected = await mockDataSource.connect({
    'host': '127.0.0.1',
    'port': 8888,
  });
  if (!connected) {
    print("通信连接失败");
    return;
  }
  print("连接状态: ${mockDataSource.isConnected}");

  // 监听数据流
  mockDataSource.parsedDataStream.listen((data) {
    print("收到数据: $data");
  });

  //mockDataSource.send("Hello Device".codeUnits);

  // 延迟 5 秒后断开
  Future.delayed(Duration(seconds: 150), () async {
    await mockDataSource.disconnect();
    print("连接已断开: ${mockDataSource.isConnected}");
  });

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
