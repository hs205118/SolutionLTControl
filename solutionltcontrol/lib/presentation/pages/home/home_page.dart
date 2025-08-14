import 'package:flutter/material.dart';
import 'widgets/connection_status_widget.dart';
import 'widgets/real_time_data_widget.dart';
import 'widgets/statistics_widget.dart';
import '../chart/data_chart_widget.dart';
import '../history/data_list_widget.dart';

class HomePage extends StatelessWidget {
  final List<String> devices; // 设备名称列表

  HomePage({required this.devices});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('数据采集系统')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 800) {
            // 宽屏布局，桌面端或平板
            return Row(
              children: [
                _buildLeftColumn(),
                Expanded(child: _buildMiddleColumn()),
                Expanded(child: _buildRightColumn()),
              ],
            );
          } else {
            // 窄屏布局，手机端使用 Tab 切换
            return DefaultTabController(
              length: 3,
              child: Column(
                children: [
                  TabBar(
                    tabs: [
                      Tab(text: '实时数据'),
                      Tab(text: '曲线图'),
                      Tab(text: '历史数据'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildMiddleColumn(),
                        _buildChartTabs(),
                        _buildRightColumn(),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
        },
      ),
    );
  }

  /// 左侧列：标题列表 + 连接状态
  Widget _buildLeftColumn() {
    return Container(
      width: 80,
      color: Colors.grey[100],
      child: Column(
        children: [
          Icon(Icons.home, size: 40),
          SizedBox(height: 16),
          ConnectionStatusWidget(),
          ...devices.map(
            (d) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Text(d, style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  /// 中间列：上半部分实时数据，下半部分曲线图
  Widget _buildMiddleColumn() {
    return Column(
      children: [
        Expanded(
          flex: 2,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: devices.length,
            itemBuilder: (context, index) {
              final device = devices[index];
              return Container(
                width: 200,
                margin: EdgeInsets.all(8),
                child: Column(
                  children: [
                    RealTimeDataWidget(deviceName: device),
                    StatisticsWidget(deviceName: device),
                  ],
                ),
              );
            },
          ),
        ),
        Expanded(flex: 3, child: _buildChartTabs()),
      ],
    );
  }

  /// 曲线图 Tabs
  Widget _buildChartTabs() {
    return DefaultTabController(
      length: devices.length,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabs: devices.map((d) => Tab(text: d)).toList(),
          ),
          Expanded(
            child: TabBarView(
              children: devices
                  .map(
                    (d) => Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: DataChartWidget(deviceName: d),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  /// 右侧列：显示最新20条数据
  Widget _buildRightColumn() {
    return ListView.builder(
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index];
        return Card(
          margin: EdgeInsets.all(8),
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  device,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Container(height: 200, child: DataListWidget(deviceName: device)),
            ],
          ),
        );
      },
    );
  }
}
