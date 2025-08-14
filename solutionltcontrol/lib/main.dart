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
    interval: const Duration(seconds: 1),
  );

  final socketClientManager = MockMultiSourceManager(
    deviceIds: ['C', 'D'],
    interval: const Duration(seconds: 1),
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

class MyApp extends StatefulWidget {
  final DataPipeline pipeline;
  const MyApp({required this.pipeline, super.key});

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
        backgroundColor: Colors.grey[100],
        appBar: AppBar(
          title: const Text('多源实222时数据监控'),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 1,
        ),
        body: ids.isEmpty
            ? const Center(child: Text('正在接收 mock 数据...'))
            : Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '组1',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: GridView.count(
                        crossAxisCount: 2,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.85,
                        children: ids.map((id) {
                          final stats = proc.getStats(id);
                          final latest = proc.getLatest(id);
                          final currentValue = latest.isNotEmpty
                              ? latest.last.value
                              : 0.0;

                          return _buildDataCard(
                            context,
                            title: _getDisplayName(id),
                            value: currentValue.toStringAsFixed(1),
                            unit: _getUnit(id),
                            stats: stats,
                            color: _getCardColor(id),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildDataCard(
    BuildContext context, {
    required String title,
    required String value,
    required String unit,
    required dynamic stats,
    required Color color,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题标签
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 实时值和单位
            Center(
              child: Column(
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: _getValueColor(title),
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        unit,
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 20),
                      Text(
                        unit,
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const Spacer(),

            // 统计信息
            Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildStatItem(
                        '平均值:',
                        (stats?.avg ?? 0).toStringAsFixed(0),
                      ),
                    ),
                    Expanded(
                      child: _buildStatItem(
                        '最大值:',
                        (stats?.max ?? 0).toStringAsFixed(0),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildStatItem(
                        '最小值:',
                        (stats?.min ?? 0).toStringAsFixed(0),
                      ),
                    ),
                    Expanded(
                      child: _buildStatItem('记录数:', '${stats?.count ?? 0}'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Row(
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
        const SizedBox(width: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey[800],
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  String _getDisplayName(String id) {
    // 根据数据源ID返回显示名称
    switch (id.toLowerCase()) {
      case 'temperature':
      case 'temp':
        return '部氏硬度计';
      case 'humidity':
      case 'water':
        return '水分仪';
      case 'pressure':
        return '压力计';
      default:
        return id;
    }
  }

  String _getUnit(String id) {
    // 根据数据源ID返回单位
    switch (id.toLowerCase()) {
      case 'temperature':
      case 'temp':
        return '';
      case 'humidity':
      case 'water':
        return '%';
      case 'pressure':
        return 'Pa';
      default:
        return '%';
    }
  }

  Color _getCardColor(String id) {
    // 根据数据源ID返回卡片颜色
    switch (id.toLowerCase()) {
      case 'temperature':
      case 'temp':
        return Colors.green;
      case 'humidity':
      case 'water':
        return Colors.green;
      case 'pressure':
        return Colors.blue;
      default:
        return Colors.green;
    }
  }

  Color _getValueColor(String title) {
    // 根据标题返回数值颜色
    switch (title) {
      case '部氏硬度计':
        return Colors.green;
      case '水分仪':
        return Colors.red;
      default:
        return Colors.green;
    }
  }
}
