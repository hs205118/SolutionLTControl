import 'dart:async';

/// 单个连接（客户端）包装：统一接口
class Connection {
  //MAC地址
  final String deviceId;

  /// 针对这个连接创建一个ID
  final String connectionId;
  final Stream<List<int>> _bytesStream;
  final Future<void> Function(List<int>) sendFn;
  final Future<void> Function() disconnectFn;

  Connection({
    required this.deviceId,
    required this.connectionId,
    required Stream<List<int>> bytesStream,
    required this.sendFn,
    required this.disconnectFn,
  }) : _bytesStream = bytesStream;

  Stream<List<int>> get bytesStream => _bytesStream;

  Future<void> send(List<int> bytes) => sendFn(bytes);

  Future<void> disconnect() => disconnectFn();
}

/// 从某个连接来的原始数据事件（带来源）
class ConnectionData {
  final String deviceId;
  final String connectionId;
  final List<int> bytes;
  final DateTime timestamp;
  String showName = '';
  String? rawDataCollectionRecordId;

  ConnectionData({
    required this.deviceId,
    required this.connectionId,
    required this.bytes,
    this.rawDataCollectionRecordId,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

//设备主动断开时，通知上层
class ConnectionEvent {
  final bool connected;

  ///如果是远程断开是否是由远程断开引起的
  ///true = 远程断开，false = 本地断开
  final bool disconnectByRemote;
  final String? reason;
  ConnectionEvent(
    this.connected, {
    this.reason,
    this.disconnectByRemote = false,
  });
}
