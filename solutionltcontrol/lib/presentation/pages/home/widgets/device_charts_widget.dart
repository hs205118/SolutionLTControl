import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import '../../../../services/data/data_processor.dart';
import 'package:fl_chart/fl_chart.dart';

class FullScreenCharts extends StatefulWidget {
  final VoidCallback onClose;

  const FullScreenCharts({required this.onClose});

  @override
  State<FullScreenCharts> createState() => _FullScreenChartsState();
}

class _FullScreenChartsState extends State<FullScreenCharts>
    with SingleTickerProviderStateMixin {
  @override
  Widget build(BuildContext context) {
    final processor = context.watch<SimpleDataProcessor>();
    final ids = processor.latestBySource.keys.toList();
    if (ids.isEmpty) {
      return const Center(child: Text("暂无设备数据"));
    }
    return Center(
      child: SizedBox(
        child: ListView.builder(
          itemCount: ids.length,
          itemBuilder: (context, index) {
            return _buildDataCard(ids[index], processor.getLatest(ids[index]));
          },
        ),
      ),
    );
  }

  Widget _buildDataCard(String id, List<ParsedData> latest) {
    ParsedData curData = latest.last;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '设备 ID: $id 数据曲线',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),

            // fl_chart 折线图
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(show: true),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: true),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        // 这里把 DateTime 转换成短字符串
                        getTitlesWidget: (value, meta) {
                          final ts = DateTime.fromMillisecondsSinceEpoch(
                            value.toInt(),
                          );
                          return Text(
                            "${ts.hour}:${ts.minute}",
                            style: const TextStyle(fontSize: 10),
                          );
                        },
                        reservedSize: 28,
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: true),
                  lineBarsData: [
                    LineChartBarData(
                      isCurved: true,
                      color: const Color(0xff4af699),
                      dotData: FlDotData(show: false),
                      spots: latest
                          .map(
                            (d) => FlSpot(
                              d.timestamp.millisecondsSinceEpoch.toDouble(),
                              d.dValue,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
