import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'presentation/pages/home/home_page.dart';
import 'services/communication/mock_multi_source_manager.dart';
import 'services/communication/multi_comm_manager.dart';
import 'services/communication/parsers/protocol_parser.dart';
import 'services/communication/parsers/data_parser.dart';
import 'services/data/data_storage.dart';
import 'services/data/data_processor.dart';
import 'services/data/data_pipeline.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'services/communication/socket_client_manager.dart';
import 'services/communication/generic_comm_manager.dart';
import 'services/communication/communication_type.dart';
import "data/datasources/communication/bluetooth_client_infomation.dart";

import 'test/bluetooth_scan_service.dart';
import 'test/bluetooth_server.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MyAppBluetoothScan());
  return;

  /*
  // 准备两个 mock 设备（模拟多客户端同时发数据）
  final mockManager = MockMultiSourceManager(
    deviceIds: ['A', 'B'],
    interval: const Duration(seconds: 1),
  );
*/
  /*
  // 获取已配对设备列表
  final devices = await getBluetoothDevices();
  for (var d in devices) {
    print(d);
  }

  final socketClientManager = GenericCommManager(
    type: CommunicationType.socketClient,
    config: {
      //'id': 'C', // 每个连接的唯一标识
      'host': '127.0.0.1', // 服务器 IP
      'port': 8888, // 服务器端口
    },
  );

  final bluthClientManager = GenericCommManager(
    type: CommunicationType.bluetoothClient,
    config: {
      //'id': 'C', // 每个连接的唯一标识
      'host': '127.0.0.1', // 服务器 IP
      'port': 8888, // 服务器端口
    },
  );
*/
  final socketClientManager = GenericCommManager(
    type: CommunicationType.socketClient,
    config: {
      //'id': 'C', // 每个连接的唯一标识
      //'host': '127.0.0.1', // 服务器 IP
      'host': '192.168.1.11', // 服务器 IP
      'port': 8888, // 服务器端口
    },
  );
  final socketClientManager1 = GenericCommManager(
    type: CommunicationType.mock,
    config: {
      'id': 'A', // 每个连接的唯一标识
      'interval': 1000, // 模拟数据发送间隔（毫秒）
    },
  );
  final socketClientManager2 = GenericCommManager(
    type: CommunicationType.mock,
    config: {
      'id': 'B', // 每个连接的唯一标识
      'interval': 1000, // 模拟数据发送间隔（毫秒）
    },
  );
  final socketClientManager3 = GenericCommManager(
    type: CommunicationType.mock,
    config: {
      'id': 'C', // 每个连接的唯一标识
      'interval': 1000, // 模拟数据发送间隔（毫秒）
    },
  );
  final multi = MultiCommManager([
    socketClientManager,
    socketClientManager1,
    socketClientManager2,
    socketClientManager3,
  ]);

  final pipeline = DataPipeline(
    multiManager: multi,
    protocolParser: SimpleProtocolParser(),
    dataParser: SimpleDataParser(),
    processor: SimpleDataProcessor(storage: MemoryDataStorage()),
  );

  // 启动管道（异步）
  pipeline.start();

  // 启动一个简单的 UI，用于查看部分统计（轮询读取内存）
  //runApp(MyApp(pipeline: pipeline));

  runApp(
    MaterialApp(
      home: ChangeNotifierProvider<SimpleDataProcessor>.value(
        value: pipeline.processor,
        child: HomePage(pipeline: pipeline),
      ),
      debugShowCheckedModeBanner: false,
    ),
  );
}
