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
    return OrientationBuilder(
      builder: (context, orientation) {
        final isLandscape = orientation == Orientation.landscape;

        return Padding(
          padding: const EdgeInsets.all(8.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: 250, // 最小高度
            ),
            child: isLandscape ? _buildGrid(ids) : _buildList(ids),
          ),
        );
      },
    );
  }

  Widget _buildList(List<String> ids) {
    final processor = context.watch<SimpleDataProcessor>();
    return Column(
      children: [
        for (var id in ids) _buildDataCard(id, processor.getLatest(id)),
      ],
    );
  }

  Widget _buildGrid(List<String> ids) {
    final processor = context.watch<SimpleDataProcessor>();
    return GridView.builder(
      itemCount: ids.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2, // 横屏每行两个
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 2.2,
      ),
      itemBuilder: (context, index) {
        final id = ids[index];
        final latest = processor.getLatest(id);
        return _buildDataCard(id, latest);
      },
    );
  }

  Widget _buildDataCard(String id, List<ParsedData> latest) {
    // 计算统计数据
    final values = latest.map((e) => e.value).toList();
    final avg = values.isNotEmpty
        ? (values.reduce((a, b) => a + b) / values.length)
        : 0.0;
    final max = values.isNotEmpty
        ? values.reduce((a, b) => a > b ? a : b)
        : 0.0;
    final min = values.isNotEmpty
        ? values.reduce((a, b) => a < b ? a : b)
        : 0.0;
    final count = values.length;

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: 150,
        minHeight: 180,
        maxWidth: 300,
        maxHeight: 250,
      ),
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 上方标签
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '超声测厚仪',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              const SizedBox(height: 8),
              // 大测量值
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      latest.isNotEmpty
                          ? latest.last.value.toStringAsFixed(3)
                          : '--',
                      key: ValueKey(
                        latest.isNotEmpty ? latest.last.value : null,
                      ),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // 统计信息行
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _buildStatItem('平均值', avg),
                  _buildStatItem('最大值', max),
                  _buildStatItem('最小值', min),
                  _buildStatItem('记录数', count.toDouble()),
                ],
              ),
              const SizedBox(height: 4),
              // 时间信息
              Text(
                latest.isNotEmpty
                    ? '时间: ${latest.last.timestamp.toLocal()}'
                    : '无数据',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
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
