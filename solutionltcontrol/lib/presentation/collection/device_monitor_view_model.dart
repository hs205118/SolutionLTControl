import 'package:flutter/material.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import '../../../../services/data/data_processor.dart';
import 'dart:async';

class DeviceMonitorViewModel extends ChangeNotifier {
  final SimpleDataProcessor dataProcessor;
  Timer? _refreshTimer;

  // 展开/折叠状态管理
  Map<String, bool> expandedDevices = {};
  Map<String, bool> collapsedCards = {};
  bool allCardsCollapsed = false;

  // 图表滑动和缩放状态
  Map<String, ChartViewState> chartViewStates = {};

  DeviceMonitorViewModel(this.dataProcessor) {
    _startAutoRefresh();
  }

  // 启动自动刷新
  void _startAutoRefresh() {
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      notifyListeners(); // 每秒通知UI刷新
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  // 获取设备列表
  List<DeviceGroupData> get deviceList => dataProcessor.listDeviceGroupData;

  // 切换全部卡片
  void toggleAllCards() {
    allCardsCollapsed = !allCardsCollapsed;
    for (var device in deviceList) {
      collapsedCards[device.deviceGroupId] = allCardsCollapsed;
    }
    notifyListeners();
  }

  // 切换单个卡片
  void toggleCard(String deviceId) {
    collapsedCards[deviceId] = !(collapsedCards[deviceId] ?? false);
    notifyListeners();
  }

  // 切换详情展开
  void toggleDeviceExpansion(String deviceId) {
    expandedDevices[deviceId] = !(expandedDevices[deviceId] ?? false);
    notifyListeners();
  }

  // 获取卡片状态
  bool isCardCollapsed(String deviceId) => collapsedCards[deviceId] ?? false;

  bool isDeviceExpanded(String deviceId) => expandedDevices[deviceId] ?? false;

  // 获取图表视图状态
  ChartViewState getChartViewState(String deviceId) {
    return chartViewStates.putIfAbsent(deviceId, () => ChartViewState());
  }

  // 更新图表视图状态
  void updateChartViewState(String deviceId, ChartViewState state) {
    chartViewStates[deviceId] = state;
    notifyListeners();
  }

  // 重置图表视图状态
  void resetChartViewState(String deviceId) {
    chartViewStates[deviceId] = ChartViewState();
    notifyListeners();
  }
}

// 图表视图状态
class ChartViewState {
  double offset = 0; // 滑动偏移
  double scale = 1.0; // 缩放比例
  int maxVisiblePoints = 50; // 最大可见点数

  ChartViewState({
    this.offset = 0,
    this.scale = 1.0,
    this.maxVisiblePoints = 50,
  });

  ChartViewState copyWith({
    double? offset,
    double? scale,
    int? maxVisiblePoints,
  }) {
    return ChartViewState(
      offset: offset ?? this.offset,
      scale: scale ?? this.scale,
      maxVisiblePoints: maxVisiblePoints ?? this.maxVisiblePoints,
    );
  }
}
