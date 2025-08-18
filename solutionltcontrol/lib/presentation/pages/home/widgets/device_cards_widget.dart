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

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300),
    );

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
                Icon(Icons.cast, color: Colors.green[600], size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ), // 内边距稍微加大，看起来更舒服
                        decoration: BoxDecoration(
                          color: const Color.fromARGB(
                            255,
                            40,
                            219,
                            46,
                          ), // 浅绿色背景
                          borderRadius: BorderRadius.circular(12), // 圆角
                        ),
                        child: Text(
                          curData.deviceName, // 设备名称
                          style: const TextStyle(
                            color: Colors.white, // 白色文本
                            fontWeight: FontWeight.bold, // 加粗
                            fontSize: 16, // 字体稍微大一点，增强清晰度
                            shadows: [
                              Shadow(
                                offset: Offset(0.5, 0.5),
                                blurRadius: 1,
                                color: Colors.black26, // 给文字加一点阴影，让白色更清晰
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        curData.dValue.toString(),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      /*
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              curData.material,
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              curData.unitName,
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      */
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
