import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';

/// 将字节列表转换为十六进制字符串
String _bytesToHexString(Uint8List bytes) {
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(' ');
}

class RawDataMonitorViewModel extends ChangeNotifier {
  final SimpleDataProcessor _dataProcessor;
  final List<StreamSubscription> _subscriptions = [];

  /// 存储每个设备的原始数据
  final Map<String, StringBuffer> _rawDataBuffers = {};

  /// 管理卡片的折叠状态
  final Set<String> _collapsedCardIds = {};

  RawDataMonitorViewModel(this._dataProcessor) {
    _listenToDevices();
  }

  /// 公开设备列表
  List<ICommManager> get deviceList => _dataProcessor.multiCommManager.managers;

  /// 获取特定设备的原始数据
  String getRawData(String deviceId) =>
      _rawDataBuffers[deviceId]?.toString() ?? '';

  /// 监听所有已连接设备的数据流
  void _listenToDevices() {
    for (var device in deviceList) {
      // 确保每个设备只被监听一次
      if (_rawDataBuffers.containsKey(device.connectionId)) continue;

      _rawDataBuffers[device.connectionId] = StringBuffer();
      final subscription = device.dataStream.listen((data) {
        final hexString = _bytesToHexString(data);
        _rawDataBuffers[device.connectionId]!.writeln(hexString);
        notifyListeners();
      });
      _subscriptions.add(subscription);
    }
  }

  /// 切换单个卡片的折叠状态
  void toggleCard(String deviceId) {
    if (_collapsedCardIds.contains(deviceId)) {
      _collapsedCardIds.remove(deviceId);
    } else {
      _collapsedCardIds.add(deviceId);
    }
    notifyListeners();
  }

  /// 切换所有卡片的折叠状态
  void toggleAllCards() {
    if (allCardsCollapsed) {
      _collapsedCardIds.clear(); // 全部展开
    } else {
      // 全部折叠
      _collapsedCardIds.addAll(deviceList.map((d) => d.connectionId));
    }
    notifyListeners();
  }

  /// 检查卡片是否折叠
  bool isCardCollapsed(String deviceId) => _collapsedCardIds.contains(deviceId);

  /// 是否所有卡片都已折叠
  bool get allCardsCollapsed => _collapsedCardIds.length == deviceList.length;

  @override
  void dispose() {
    for (var sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }
}
