import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'widgets/device_cards_widget.dart';
import '../../../../services/data/data_processor.dart';
import 'widgets/real_time_cards_panel.dart';
import '../../../../services/data/data_pipeline.dart';

// 创建一个 StatefulWidget 包裹原本的 ListView
class RealtimeHomePageSections extends StatefulWidget {
  const RealtimeHomePageSections({Key? key}) : super(key: key);

  @override
  State<RealtimeHomePageSections> createState() =>
      RealtimeHomePageSectionsState();
}

class RealtimeHomePageSectionsState extends State<RealtimeHomePageSections> {
  OverlayEntry? _fullscreenEntry;

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        // 卡片区域
        _buildSection(
          "",
          _buildDeviceCards(),
          () => _showFullscreen("", _buildDeviceCards()),
        ),

        // 曲线区域
        _buildSection(
          "曲线区域",
          _buildCharts(),
          () => _showFullscreen("曲线区域", _buildCharts()),
        ),

        // 表格区域
        _buildSection(
          "表格区域",
          _buildTable(),
          () => _showFullscreen("表格区域", _buildTable()),
        ),
      ],
    );
  }

  void _showFullscreen(String title, Widget content) {
    _fullscreenEntry = OverlayEntry(
      builder: (context) {
        return Positioned.fill(
          child: Material(
            color: Colors.white,
            child: Column(
              children: [
                _buildTopBar(
                  title: title,
                  isFullscreen: true,
                  onClose: _closeFullscreen,
                ),
                Expanded(child: content),
              ],
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(_fullscreenEntry!);
  }

  void _closeFullscreen() {
    _fullscreenEntry?.remove();
    _fullscreenEntry = null;
  }

  Widget _buildTopBar({
    required String title,
    required bool isFullscreen,
    VoidCallback? onClose,
  }) {
    return Container(
      color: Colors.blueGrey,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(color: Colors.white, fontSize: 18),
          ),
          const Spacer(),
          if (isFullscreen && onClose != null)
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: onClose,
            ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, Widget content, VoidCallback onMaximize) {
    return Card(
      margin: const EdgeInsets.all(8),
      child: Column(
        children: [
          Container(
            color: const Color.fromARGB(255, 247, 245, 245),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Text(title, style: const TextStyle(fontSize: 16)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.fullscreen),
                  onPressed: onMaximize,
                ),
              ],
            ),
          ),
          // 这里使用 SizedBox + 最小高度
          // 这里使用 SizedBox + 最小高度
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 100),
            child: content,
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceCards() {
    //final processor = context.watch<SimpleDataProcessor>();
    //final deviceIds = processor.latestBySource.keys.toList();
    //if (deviceIds.isEmpty) return const Center(child: Text("暂无设备数据"));
    //List<ParsedData> fD = processor.getLatest(deviceIds[0]);
    //String ss = fD.last.value.toString();
    //return Center(child: Text(ss));

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: 150, // 最小高度
        maxHeight: 300, // 可选：限制最大高度
      ),
      child: FullScreenCards(onClose: _closeFullscreen),
    );
  }

  Widget _buildCharts() {
    final processor = context.watch<SimpleDataProcessor>();
    final ids = processor.latestBySource.keys.toList();
    if (ids.isEmpty) return const Center(child: Text("暂无曲线数据"));

    // 这里简单示例，每个设备一个占位曲线图
    return SizedBox(
      height: 200,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: ids.length,
        itemBuilder: (context, index) {
          final id = ids[index];
          final latest = processor.getLatest(id);
          return Container(
            width: 200,
            margin: const EdgeInsets.all(8),
            color: Colors.blue[100],
            child: Center(
              child: Text(
                "$id 曲线 (${latest.isNotEmpty ? latest.last.value.toStringAsFixed(2) : '--'})",
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTable() {
    final processor = context.watch<SimpleDataProcessor>();
    final ids = processor.latestBySource.keys.toList();
    if (ids.isEmpty) return const Center(child: Text("暂无表格数据"));

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: ids.length,
      itemBuilder: (context, index) {
        final id = ids[index];
        final latest = processor.getLatest(id);
        return ListTile(
          title: Text(id),
          subtitle: Text(
            latest.isNotEmpty
                ? "最新值: ${latest.last.value.toStringAsFixed(2)}"
                : "暂无数据",
          ),
        );
      },
    );
  }
}
