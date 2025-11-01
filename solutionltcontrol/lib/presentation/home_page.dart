import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import 'collection/device_monitor_screen.dart';
import 'scan/scan_page.dart';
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
    final languageProvider = context.watch<LanguageProvider>();
    final multiManager = context.read<MultiCommManager>();

    final List<Widget> pages = [
      Center(child: ScanPage(multi: multiManager)),
      Center(child: DeviceMonitorScreen()),
      Center(child: InspectionPage(multi: multiManager)),
      Center(child: ReportPage(multi: multiManager)),
      Center(child: ProfilePage(multi: multiManager)),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex, // 只切换显示，不销毁
        children: pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.qr_code_scanner),
            label: languageProvider.translate('scan'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.sensors),
            label: languageProvider.translate('collection'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.assignment_turned_in),
            label: languageProvider.translate('inspection'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.insert_chart),
            label: languageProvider.translate('report'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.account_circle),
            label: languageProvider.translate('profile'),
          ),
        ],
      ),
    );
  }
}
