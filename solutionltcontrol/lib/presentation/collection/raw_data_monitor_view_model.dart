import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/datasources/communication/connection.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';

/// 将字节列表转换为十六进制字符串
String _bytesToHexString(List<int> bytes) {
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(' ');
}

class RawDataMonitorViewModel extends ChangeNotifier {
  final SimpleDataProcessor _dataProcessor;
  // 修改：现在只需要一个订阅
  StreamSubscription? _subscription;

  /// 存储每个设备的原始数据
  final Map<String, StringBuffer> _rawDataBuffers = {};

  /// 管理卡片的折叠状态
  final Set<String> _collapsedCardIds = {};

  RawDataMonitorViewModel(this._dataProcessor) {
    // 修改：调用新的监听方法
    _listenToRawDataStream();
  }

  /// 公开设备列表
  List<ICommManager> get deviceList => _dataProcessor.multiCommManager.managers;

  /// 获取特定设备的原始数据
  String getRawData(String deviceId) =>
      _rawDataBuffers[deviceId]?.toString() ?? '';

  /// 修改：监听来自 SimpleDataProcessor 的集中式原始数据流
  void _listenToRawDataStream() {
    // 初始化所有已知设备的缓冲区
    for (var device in deviceList) {
      _rawDataBuffers.putIfAbsent(device.connectionId, () => StringBuffer());
    }

    _subscription =
        _dataProcessor.rawConnectionDataStream.listen((ConnectionData data) {
      final hexString = _bytesToHexString(data.bytes);

      // 确保缓冲区存在
      final buffer =
          _rawDataBuffers.putIfAbsent(data.connectionId, () => StringBuffer());

      buffer.writeln(hexString);
      notifyListeners();
    });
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
    // 修改：取消单个订阅
    _subscription?.cancel();
    super.dispose();
  }
}
