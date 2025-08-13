import 'package:flutter/material.dart';
import 'services/communication/mock_multi_source_manager.dart';
import 'services/communication/multi_comm_manager.dart';
import 'services/communication/parsers/protocol_parser.dart';
import 'services/communication/parsers/data_parser.dart';
import 'services/data/data_storage.dart';
import 'services/data/data_processor.dart';
import 'services/data/data_pipeline.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 准备两个 mock 设备（模拟多客户端同时发数据）
  final mockManager = MockMultiSourceManager(
    deviceIds: ['A', 'B'],
    interval: Duration(seconds: 1),
  );

  final multi = MultiCommManager([mockManager]);

  final pipeline = DataPipeline(
    multiManager: multi,
    protocolParser: SimpleProtocolParser(),
    dataParser: SimpleDataParser(),
    processor: SimpleDataProcessor(storage: MemoryDataStorage()),
  );

  // 启动管道（异步）
  pipeline.start();

  // 启动一个简单的 UI，用于查看部分统计（轮询读取内存）
  runApp(MyApp(pipeline: pipeline));
}

class MyApp extends StatefulWidget {
  final DataPipeline pipeline;
  MyApp({required this.pipeline});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final SimpleDataProcessor proc;
  @override
  void initState() {
    super.initState();
    proc = widget.pipeline.processor;
    // 刷新 UI
    Future.doWhile(() async {
      await Future.delayed(Duration(seconds: 1));
      if (mounted) setState(() {});
      return true; // 永远刷新（方便观察），你可以用更优的方式订阅
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = proc.latestBySource.keys.toList();
    if (ids.isEmpty) {
      return MaterialApp(
        home: Scaffold(body: Center(child: Text('正在接收 mock 数据...'))),
      );
    }
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: Text('Multi-source Demo')),
        body: ListView(
          children: ids.map((id) {
            final stats = proc.getStats(id);
            final latest = proc.getLatest(id);
            return Card(
              child: ListTile(
                title: Text(id),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '最新 ${latest.length} 条: ${latest.map((e) => e.value.toStringAsFixed(2)).join(', ')}',
                    ),
                    Text(
                      'min:${stats?.min ?? 0}, max:${stats?.max ?? 0}, avg:${stats?.avg.toStringAsFixed(2)}',
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
