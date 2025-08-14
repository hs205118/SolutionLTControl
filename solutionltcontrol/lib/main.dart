import 'package:flutter/material.dart';
import 'services/communication/mock_multi_source_manager.dart';
import 'services/communication/multi_comm_manager.dart';
import 'services/communication/parsers/protocol_parser.dart';
import 'services/communication/parsers/data_parser.dart';
import 'services/data/data_storage.dart';
import 'services/data/data_processor.dart';
import 'services/data/data_pipeline.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 准备两个 mock 设备（模拟多客户端同时发数据）
  final mockManager = MockMultiSourceManager(
    deviceIds: ['A', 'B'],
    interval: Duration(seconds: 1),
  );

  final socketClientManager = MockMultiSourceManager(
    deviceIds: ['C', 'D'],
    interval: Duration(seconds: 1),
  );

  final multi = MultiCommManager([mockManager, socketClientManager]);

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

class RealtimeDataPanel extends StatelessWidget {
  final SimpleDataProcessor processor;
  const RealtimeDataPanel({Key? key, required this.processor})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final ids = processor.latestBySource.keys.toList();
    if (ids.isEmpty) {
      return Center(
        child: Text(
          '暂无实时数据',
          style: TextStyle(fontSize: 16, color: Colors.grey),
        ),
      );
    }

    return OrientationBuilder(
      builder: (context, orientation) {
        final isLandscape = orientation == Orientation.landscape;
        return Padding(
          padding: const EdgeInsets.all(8.0),
          child: isLandscape ? _buildGrid(ids) : _buildList(ids),
        );
      },
    );
  }

  Widget _buildList(List<String> ids) {
    return ListView.builder(
      itemCount: ids.length,
      itemBuilder: (context, index) {
        final id = ids[index];
        final latest = processor.getLatest(id);
        return _buildDataCard(id, latest);
      },
    );
  }

  Widget _buildGrid(List<String> ids) {
    return GridView.builder(
      itemCount: ids.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2, // 横屏每行两个
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 2.2, // 控制卡片比例
      ),
      itemBuilder: (context, index) {
        final id = ids[index];
        final latest = processor.getLatest(id);
        return _buildDataCard(id, latest);
      },
    );
  }

  Widget _buildDataCard(String id, List<DataPoint> latest) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              id,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Spacer(),
            AnimatedSwitcher(
              duration: Duration(milliseconds: 300),
              child: Text(
                latest.isNotEmpty ? latest.last.value.toStringAsFixed(2) : '--',
                key: ValueKey(latest.isNotEmpty ? latest.last.value : null),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: Colors.blueAccent,
                ),
              ),
            ),
            SizedBox(height: 4),
            Text(
              latest.isNotEmpty
                  ? '时间: ${latest.last.timestamp.toLocal()}'
                  : '无数据',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

class MyApp extends StatefulWidget {
  final DataPipeline pipeline;
  const MyApp({required this.pipeline, Key? key}) : super(key: key);

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final SimpleDataProcessor proc;

  @override
  void initState() {
    super.initState();
    proc = widget.pipeline.processor;
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) setState(() {});
      return true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = proc.latestBySource.keys.toList();
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('多源实时数据监控')),
        body: ids.isEmpty
            ? const Center(child: Text('正在接收 mock 数据...'))
            : LayoutBuilder(
                builder: (context, constraints) {
                  final crossAxisCount = constraints.maxWidth > 600
                      ? 2
                      : 1; // 横屏两列，竖屏一列
                  return GridView.count(
                    crossAxisCount: crossAxisCount,
                    padding: const EdgeInsets.all(8),
                    childAspectRatio: 1.3,
                    children: ids.map((id) {
                      final stats = proc.getStats(id);
                      final latest = proc.getLatest(id);
                      return Card(
                        elevation: 4,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                id,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'min: ${stats?.min ?? 0}, max: ${stats?.max ?? 0}, avg: ${stats?.avg.toStringAsFixed(2)}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 12),
                              Expanded(
                                child: LineChart(
                                  LineChartData(
                                    gridData: FlGridData(show: true),
                                    titlesData: FlTitlesData(show: false),
                                    borderData: FlBorderData(show: false),
                                    lineBarsData: [
                                      LineChartBarData(
                                        spots: latest
                                            .asMap()
                                            .entries
                                            .map(
                                              (e) => FlSpot(
                                                e.key.toDouble(),
                                                e.value.value,
                                              ),
                                            )
                                            .toList(),
                                        isCurved: true,
                                        color: Colors.blue,
                                        barWidth: 2,
                                        dotData: FlDotData(show: false),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '最新数据: ${latest.map((e) => e.value.toStringAsFixed(2)).join(', ')}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
      ),
    );
  }
}
