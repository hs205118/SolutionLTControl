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
