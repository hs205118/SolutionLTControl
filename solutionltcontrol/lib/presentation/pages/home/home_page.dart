import 'package:flutter/material.dart';
import 'widgets/header_buttons_widget.dart';
import 'widgets/device_cards_widget.dart';
import 'widgets/device_charts_widget.dart';
import 'widgets/device_table_widget.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('多源数据监控'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 1,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 顶部按钮行（设置、扫描等）
            const HeaderButtonsWidget(),

            // 卡片区（显示设备名字、实时值、最大最小值）
            Expanded(flex: 3, child: DeviceCardsWidget()),

            // 曲线图区（每个设备一条图）
            Expanded(flex: 4, child: DeviceChartsWidget()),

            // 实时数据表格
            Expanded(flex: 2, child: DeviceTableWidget()),
          ],
        ),
      ),
    );
  }
}
