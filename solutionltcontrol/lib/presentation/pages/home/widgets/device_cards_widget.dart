import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import '../../../../services/data/data_processor.dart';

class FullScreenCards extends StatefulWidget {
  final VoidCallback onClose;

  const FullScreenCards({required this.onClose});

  @override
  State<FullScreenCards> createState() => _FullScreenCardsState();
}

class _FullScreenCardsState extends State<FullScreenCards>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300),
    );

    _scale = Tween<double>(
      begin: 0.95,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _fade = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bluetooth, color: Colors.grey[600], size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        curData.dValue.toString(),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'MAC: ADASDSDSD',
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    //color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      //color: getConnectionStateColor(connectionState),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    'ttttt',
                    //getConnectionStateText(connectionState),
                    style: TextStyle(
                      //color: getConnectionStateColor(connectionState),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (true) ...[
                  SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'RSSI:  dBm',
                      style: TextStyle(color: Colors.blue, fontSize: 10),
                    ),
                  ),
                ],
                Spacer(),
                ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  child: Text('断开', style: TextStyle(fontSize: 14)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // 辅助方法：统计项小 Widget
  Widget _buildStatItem(String label, double value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
        const SizedBox(width: 4),
        Text(
          value.toStringAsFixed(3),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}
