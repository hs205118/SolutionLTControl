import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import '../../../../services/data/data_processor.dart';
import '../../../../services/data/data_pipeline.dart';
import 'realtime_home_page_sections.dart';
import 'setting_page.dart';
import '../../../config/theme_provider.dart';
import '../../../config/app_theme.dart';
import 'scan_page.dart';
import 'inspection_page.dart';

class HomePage extends StatefulWidget {
  final DataPipeline pipeline;
  final ThemeProvider themeProvider;

  const HomePage({
    required this.themeProvider,
    required this.pipeline,
    super.key,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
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
      Center(child: InspectionPage()),
      Center(child: ScanPage(multi: widget.pipeline.multiManager)),
      Center(child: Text("导出页面")),
      Center(child: SettingsPage(themeProvider: widget.themeProvider)),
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
          BottomNavigationBarItem(icon: Icon(Icons.fact_check), label: "巡检"),
          BottomNavigationBarItem(
            icon: Icon(Icons.qr_code_scanner),
            label: "扫描",
          ),
          BottomNavigationBarItem(icon: Icon(Icons.file_download), label: "报告"),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: "设置"),
        ],
      ),
    );
  }

  Widget _buildHomePage() {
    return DeviceMonitorScreen();
  }
}
