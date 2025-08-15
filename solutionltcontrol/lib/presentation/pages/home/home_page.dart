import 'package:flutter/material.dart';
import '../../../../services/data/data_processor.dart';
import '../../../../services/data/data_pipeline.dart';

class HomePage extends StatefulWidget {
  final DataPipeline pipeline;

  const HomePage({required this.pipeline, super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  OverlayEntry? _fullscreenEntry;
  int _selectedIndex = 0;

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> _pages = [
      Center(child: _buildHomePage()),
      Center(child: Text("扫描页面")),
      Center(child: Text("导出页面")),
      Center(child: Text("设置页面")),
    ];

    return Scaffold(
      //appBar: AppBar(title: Text(["主页", "扫描", "导出", "设置"][_selectedIndex])),
      body: _pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: "主页"),
          BottomNavigationBarItem(
            icon: Icon(Icons.qr_code_scanner),
            label: "扫描",
          ),
          BottomNavigationBarItem(icon: Icon(Icons.file_download), label: "导出"),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: "设置"),
        ],
      ),
    );
  }

  Expanded _buildHomePage() {
    return Expanded(
      child: ListView(
        children: [
          // 卡片区域
          _buildSection(
            "设备卡片区域",
            _deviceCardContent(),
            () => _showFullscreen("设备卡片区域", _deviceCardContent()),
          ),

          // 曲线区域
          _buildSection(
            "曲线区域",
            _chartContent(),
            () => _showFullscreen("曲线区域", _chartContent()),
          ),

          // 表格区域
          _buildSection(
            "表格区域",
            _tableContent(),
            () => _showFullscreen("表格区域", _tableContent()),
          ),
        ],
      ),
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
            color: Colors.grey[300],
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
          SizedBox(height: 200, child: content),
        ],
      ),
    );
  }

  // ===== 模拟内容区域（你这里接 pipeline 数据） =====
  Widget _deviceCardContent() {
    final deviceIds = widget.pipeline.processor.latestBySource.keys.toList();
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      itemCount: deviceIds.length,
      itemBuilder: (context, index) {
        return Container(
          width: 150,
          margin: const EdgeInsets.all(8),
          color: Colors.orange[200],
          child: Center(child: Text("设备 ${deviceIds[index]}")),
        );
      },
    );
  }

  Widget _chartContent() {
    return Center(child: Text("这里是曲线图区域"));
  }

  Widget _tableContent() {
    return ListView.builder(
      itemCount: 20, // 假设20条数据
      itemBuilder: (context, index) {
        return ListTile(
          title: Text("数据 ${index + 1}"),
          subtitle: const Text("详细信息..."),
        );
      },
    );
  }
}
