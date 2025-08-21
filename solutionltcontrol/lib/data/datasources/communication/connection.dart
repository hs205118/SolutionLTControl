import 'dart:async';

/// 单个连接（客户端）包装：统一接口
class Connection {
  /// 针对这个连接创建一个ID
  final String id;
  final Stream<List<int>> _bytesStream;
  final Future<void> Function(List<int>) sendFn;
  final Future<void> Function() disconnectFn;

  Connection({
    required this.id,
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
  final String connectionId;
  final List<int> bytes;
  final DateTime timestamp;

  ConnectionData({
    required this.connectionId,
    required this.bytes,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}
