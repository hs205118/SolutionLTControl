import 'package:flutter/material.dart';
//import 'device_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

class HomePage2 extends StatelessWidget {
  const HomePage2({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '设备监控面板',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const DeviceDashboard(),
    );
  }
}

class DeviceDashboard extends StatelessWidget {
  const DeviceDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final devices = [
      DeviceData(
        name: "超声测厚仪",
        material: "铸铁",
        unit: "mm",
        value: 56.294,
        min: 56.294,
        max: 56.294,
        avg: 56.294,
        count: 1,
        history: [55.1, 55.5, 56.0, 56.3, 56.29, 56.294],
      ),
      DeviceData(
        name: "透光率仪",
        material: "玻璃",
        unit: "%",
        value: 87.5,
        min: 85.0,
        max: 90.0,
        avg: 87.3,
        count: 8,
        history: [85, 86, 88, 90, 87, 87.5],
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text("设备监控面板")),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: devices.length,
        itemBuilder: (context, index) {
          return DeviceCard(device: devices[index]);
        },
      ),
    );
  }
}

class DeviceCard extends StatelessWidget {
  final DeviceData device;
  const DeviceCard({super.key, required this.device});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 12),
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 设备名称
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                device.name,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
            const SizedBox(height: 12),

            // 实时值
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    device.value.toStringAsFixed(3),
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.green),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    device.unit,
                    style: const TextStyle(fontSize: 16, color: Colors.green),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // 物料名称
            Text(
              device.material,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),

            const SizedBox(height: 8),

            // 统计数据
            Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                _buildStat("最大值", device.max),
                _buildStat("最小值", device.min),
                _buildStat("平均值", device.avg),
                _buildStat("记录数", device.count.toDouble()),
              ],
            ),

            const SizedBox(height: 16),

            // 曲线图
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  gridData: const FlGridData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: device.history
                          .asMap()
                          .entries
                          .map((e) => FlSpot(e.key.toDouble(), e.value))
                          .toList(),
                      isCurved: true,
                      color: Colors.blue,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(show: false),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 历史数据表格
            Table(
              border: TableBorder.all(color: Colors.grey.shade300),
              columnWidths: const {
                0: FlexColumnWidth(1),
                1: FlexColumnWidth(2),
              },
              children: [
                const TableRow(
                  decoration: BoxDecoration(color: Color(0xFFEFEFEF)),
                  children: [
                    Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        "序号",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        "值",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                ...device.history.asMap().entries.map(
                  (e) => TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text("${e.key + 1}"),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text("${e.value}"),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStat(String label, double value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 14)),
        const SizedBox(width: 4),
        Text(
          value.toStringAsFixed(3),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ],
    );
  }
}

class DeviceData {
  final String name;
  final String material;
  final String unit;
  final double value;
  final double min;
  final double max;
  final double avg;
  final int count;
  final List<double> history;

  DeviceData({
    required this.name,
    required this.material,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    required this.avg,
    required this.count,
    required this.history,
  });
}
