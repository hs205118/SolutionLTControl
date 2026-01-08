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

  // 获取设备列表（按 mtCode + unitCode 分组合并）
  List<MergedDeviceGroupData> get deviceList {
    final allGroups = dataProcessor.listDeviceGroupData;

    // 使用 Map 来合并相同 mtCode + unitCode 的设备
    final Map<String, MergedDeviceGroupData> mergedGroups = {};

    for (var group in allGroups) {
      if (group.data.isEmpty) continue;

      // 获取第一条数据的 mtCode 和 unitCode 作为分组依据
      final firstData = group.data.first;
      //final mtCode = firstData.mtypeCode.toString();
      //final unitCode = firstData.dtypeCode.toString();
      //final groupKey = '${mtCode}_$unitCode';
      final groupKey = firstData.deviceId;

      if (mergedGroups.containsKey(groupKey)) {
        // 合并数据：将当前组添加到已存在的组中
        mergedGroups[groupKey]!.originalGroups.add(group);
      } else {
        // 创建新的合并组
        mergedGroups[groupKey] = MergedDeviceGroupData(
          deviceGroupId: groupKey,
          originalGroups: [group],
        );
      }
    }

    return mergedGroups.values.toList();
  }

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

// 合并后的设备组数据（用于 UI 层展示）
class MergedDeviceGroupData {
  final String deviceGroupId;
  final List<DeviceGroupData> originalGroups;

  MergedDeviceGroupData({
    required this.deviceGroupId,
    required this.originalGroups,
  });

  // 获取最新的一条数据（用于实时数据显示）
  ParsedData? get latestData {
    if (originalGroups.isEmpty) return null;

    ParsedData? latest;
    for (var group in originalGroups) {
      if (group.data.isNotEmpty) {
        final lastData = group.data.last;
        if (latest == null || lastData.timestamp.isAfter(latest.timestamp)) {
          latest = lastData;
        }
      }
    }
    return latest;
  }

  // 获取所有数据（用于历史数据表格，按时间排序）
  List<ParsedData> get allData {
    final List<ParsedData> combined = [];
    for (var group in originalGroups) {
      combined.addAll(group.data);
    }
    // 按时间降序排序（最新的在前）
    combined.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return combined;
  }

  // 获取统计信息（合并所有组的统计）
  DataStatistics? get stats {
    if (originalGroups.isEmpty) return null;
    return originalGroups.first.stats;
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
