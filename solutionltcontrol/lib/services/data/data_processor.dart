import '../../data/models/parsed_data.dart';
import 'package:flutter/foundation.dart';
import 'data_storage.dart';
import 'dart:async';

class DataStatistics {
  double min = double.infinity;
  double max = -double.infinity;
  double sum = 0.0;
  int count = 0;

  void add(double v) {
    if (v < min) min = v;
    if (v > max) max = v;
    sum += v;
    count++;
  }

  double get avg => count == 0 ? 0.0 : sum / count;
}

//一组数据（一个连接可能对应多个设备分组数据）
class DeviceGroupData {
  final String deviceGroupId;

  ///这个分组对应N份数据
  final List<ParsedData> data;
  //对应这个分组的统计数据
  final DataStatistics stats;
  DeviceGroupData({
    required this.deviceGroupId,
    required this.data,
    required this.stats,
  });

  void addData(ParsedData d) {
    data.add(d);
    stats.add(d.dValue);
  }
}

class SimpleDataProcessor extends ChangeNotifier {
  final BaseDataStorage storage;
  final List<DeviceGroupData> listDeviceGroupData = [];

  SimpleDataProcessor({required this.storage});

  Future<void> process(ParsedData d) async {
    await storage.saveData(d);

    //添加一条数据
    addDataToGroup(d);

    scheduleMicrotask(() {
      notifyListeners(); // 确保在主线程调用
    });
  }

  void addDataToGroup(ParsedData newData) {
    // 查找是否已有该 groupId
    final group = listDeviceGroupData.firstWhere(
      (g) => g.deviceGroupId == newData.deviceGroupId,
      orElse: () {
        // 如果没有，就创建新的 group
        final newGroup = DeviceGroupData(
          deviceGroupId: newData.deviceGroupId,
          data: [],
          stats: DataStatistics(),
        );
        listDeviceGroupData.add(newGroup);
        return newGroup;
      },
    );

    // 添加数据
    group.addData(newData);
  }

  DeviceGroupData getLatest(String deviceGroupId) =>
      listDeviceGroupData.lastWhere((g) => g.deviceGroupId == deviceGroupId);
}
