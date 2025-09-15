import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import '../../../../services/data/data_processor.dart';
import '../../../../services/data/data_pipeline.dart';

import 'setting_page.dart';
import '../../../config/theme_provider.dart';
import '../../../config/app_theme.dart';
import 'scan_page.dart';
import 'inspection_page.dart';
import 'data_page.dart';
import '../../../config/language_provider.dart';
import 'profile_page.dart';

class HomePage extends StatefulWidget {
  final DataPipeline pipeline;

  const HomePage({required this.pipeline, super.key});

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
    final languageProvider = context.read<LanguageProvider>();

    final List<Widget> _pages = [
      Center(
        child: ScanPage(
          multi: widget.pipeline.multiManager,
          settingsConfig: widget.pipeline.latestConfig,
        ),
      ),
      Center(child: DeviceMonitorScreen()),
      Center(child: InspectionPage()),
      Center(child: Text("导出页面")),
      Center(child: ProfilePage()),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex, // 只切换显示，不销毁
        children: _pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.qr_code_scanner),
            label: languageProvider.translate('scan'),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.sensors),
            label: languageProvider.translate('collection'),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.assignment_turned_in),
            label: languageProvider.translate('inspection'),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.insert_chart),
            label: languageProvider.translate('report'),
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.account_circle),
            label: languageProvider.translate('profile'),
          ),
        ],
      ),
    );
  }
}
