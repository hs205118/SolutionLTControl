import 'package:flutter/material.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import '../../../../services/data/data_processor.dart';
import 'dart:async';
import 'utils/display_utils.dart';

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
  // ═══════════════════════════════════════════════════════════════════════════
  // 【重要】每次调用此 getter 都会重新构建 MergedDeviceGroupData
  // 这确保了新数据到来时，lineGroups 会被正确更新
  // ═══════════════════════════════════════════════════════════════════════════
  List<MergedDeviceGroupData> get deviceList {
    final allGroups = dataProcessor.listDeviceGroupData;

    // 使用 Map 来合并相同 deviceId 的设备
    final Map<String, List<DeviceGroupData>> groupsByDeviceId = {};

    for (var group in allGroups) {
      if (group.data.isEmpty) continue;

      // 获取第一条数据的 deviceId 作为分组依据
      final firstData = group.data.first;
      final groupKey = firstData.deviceId;

      if (groupsByDeviceId.containsKey(groupKey)) {
        groupsByDeviceId[groupKey]!.add(group);
      } else {
        groupsByDeviceId[groupKey] = [group];
      }
    }

    // 创建 MergedDeviceGroupData，构造函数中会自动构建 lineGroups
    return groupsByDeviceId.entries.map((entry) {
      return MergedDeviceGroupData(
        deviceGroupId: entry.key,
        originalGroups: entry.value,
      );
    }).toList();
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
// ═══════════════════════════════════════════════════════════════════════════════
// 【数据结构说明】
// MergedDeviceGroupData 是 UI 层最顶层的数据容器，按 deviceId 合并设备数据
//
// 层级结构:
// MergedDeviceGroupData (按 deviceId 合并)
//   ├── originalGroups: List<DeviceGroupData> (按 deviceGroupId 分组)
//   │     └── DeviceGroupData.data: List<ParsedData>
//   │
//   └── lineGroups: Map<String, LineGroupData> (按 lineGroupId 分组，用于曲线绘制)
//         └── LineGroupData.data: List<ParsedData> (同一条曲线的所有数据点)
//
// 分组ID说明:
// - deviceId: 硬件设备唯一标识 (如蓝牙MAC地址)
// - deviceGroupId: connectionId + mtypeCode (设备连接 + 主类型)
// - lineGroupId: deviceId + mtypeCode + dtypeCode (硬件设备 + 主类型 + 子类型)
//               ↑ 注意：使用 deviceId 而非 connectionId，确保同一设备的数据始终归入同一曲线
//
// 使用场景:
// - originalGroups: 用于实时数据显示、历史表格等
// - lineGroups: 用于曲线图绘制，每个 LineGroupData 对应一条独立的曲线
// ═══════════════════════════════════════════════════════════════════════════════
class MergedDeviceGroupData {
  final String deviceGroupId;
  final List<DeviceGroupData> originalGroups;

  // ═══════════════════════════════════════════════════════════════════════════
  // 【曲线数据】按 lineGroupId 分组的数据，用于绘制独立的曲线
  // Key: lineGroupId (deviceId + mtypeCode + dtypeCode)
  // Value: LineGroupData (该曲线的所有数据点和统计信息)
  // 注意：使用 deviceId 确保同一硬件设备的数据总是归入同一曲线
  // ═══════════════════════════════════════════════════════════════════════════
  final Map<String, LineGroupData> lineGroups = {};

  MergedDeviceGroupData({
    required this.deviceGroupId,
    required this.originalGroups,
  }) {
    // 初始化时，从 originalGroups 中提取并按 lineGroupId 分组
    _buildLineGroups();
  }

  /// 从 originalGroups 中构建 lineGroups
  /// 遍历所有 DeviceGroupData 中的 ParsedData，按 lineGroupId 分组
  void _buildLineGroups() {
    lineGroups.clear();
    for (var group in originalGroups.reversed) {
      for (var data in group.data) {
        final lineGroupId = _getLineGroupId(data);
        if (!lineGroups.containsKey(lineGroupId)) {
          lineGroups[lineGroupId] = LineGroupData(
            lineGroupId: lineGroupId,
            unitName: data.unitName,
            material: data.material,
          );
        }
        lineGroups[lineGroupId]!.addData(data);
      }
    }
  }

  /// 当新数据添加到 originalGroups 时，同步更新 lineGroups
  /// 这个方法应该在 DeviceGroupData.addData 之后调用
  void refreshLineGroups() {
    _buildLineGroups();
  }

  /// 添加单条数据到对应的 lineGroup（增量更新，性能更好）
  void addDataToLineGroup(ParsedData data) {
    final lineGroupId = _getLineGroupId(data);
    if (!lineGroups.containsKey(lineGroupId)) {
      lineGroups[lineGroupId] = LineGroupData(
        lineGroupId: lineGroupId,
        unitName: data.unitName,
        material: data.material,
      );
    }
    lineGroups[lineGroupId]!.addData(data);
  }

  /// 计算 lineGroupId
  /// lineGroupId = deviceId + mtypeCode + dtypeCode
  /// 注意：使用 deviceId 而不是 connectionId，因为 connectionId 每次连接会变化
  /// deviceId 才是硬件设备的唯一标识（如蓝牙 MAC 地址）
  String _getLineGroupId(ParsedData data) {
    return '${data.connectionId}_${data.mtypeCode}_${data.dtypeCode}';
  }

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

// ═══════════════════════════════════════════════════════════════════════════════
// 【曲线组数据】每条独立曲线的数据容器
// 用于曲线图绘制，每个 LineGroupData 实例代表一条独立的曲线
// ═══════════════════════════════════════════════════════════════════════════════
class LineGroupData {
  /// 曲线唯一标识: deviceId + mtypeCode + dtypeCode
  /// 使用 deviceId（硬件设备ID）确保同一设备的数据始终在同一条曲线
  final String lineGroupId;

  /// 该曲线的单位名称 (如 "dBA", "dBC")
  final String unitName;

  /// 该曲线的材料/测量项名称
  final String material;

  /// 该曲线的所有数据点，按时间顺序排列
  final List<ParsedData> data = [];

  /// 该曲线的统计信息
  final DataStatistics stats = DataStatistics();

  LineGroupData({
    required this.lineGroupId,
    required this.unitName,
    this.material = '',
  });

  /// 添加数据点到该曲线
  void addData(ParsedData d) {
    data.add(d);
    stats.add(d.dValue, d.nDecimalPlaces);
  }

  /// 获取最新数据点
  ParsedData? get latestData => data.isNotEmpty ? data.last : null;

  /// 获取曲线显示名称（使用单位名称）
  String get displayUnitName => formatUnitMaterial(unitName, material);

  String get displayName =>
      displayUnitName.isNotEmpty ? displayUnitName : lineGroupId;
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
