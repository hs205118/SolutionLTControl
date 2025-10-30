import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import 'scan/scan_page.dart';
import '../../../services/data/data_pipeline.dart';
import 'inspection/inspection_page.dart';
import 'home/data_page.dart';
import '../../config/language_provider.dart';
import 'profile/profile_page.dart';
import 'report/report_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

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
    debugPrint('build HomePage');
    final languageProvider = context.read<LanguageProvider>();
    final multiManager = context.read<MultiCommManager>();
    debugPrint('MultiCommManager in HomePage: $multiManager');

    final List<Widget> _pages = [
      Center(child: ScanPage(multi: multiManager)),
      Center(child: DeviceMonitorScreen()),
      Center(child: InspectionPage(multi: multiManager)),
      Center(child: ReportPage(multi: multiManager)),
      Center(child: ProfilePage(multi: multiManager)),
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
