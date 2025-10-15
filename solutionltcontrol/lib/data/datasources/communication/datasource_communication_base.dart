import 'dart:async';

import 'package:flutter/widgets.dart';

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

/// 定义通信数据源的基础接口
/// 所有通信方式都必须实现这个接口

/// 基础通信数据源（单连接或 server 管理层）
abstract class DataSourceCommunicationBase {
  // 新增：连接状态流，true = 已连接，false = 已断开
  @protected
  StreamController<ConnectionEvent> connectionController =
      StreamController<ConnectionEvent>.broadcast();

  @protected
  var streamController = StreamController<List<int>>.broadcast();

  /// 输出原始字节数据流（来自各个客户端/设备的原始 bytes）
  Stream<List<int>> get dataStream => streamController.stream;

  /// 子类应在连接/断开时通过此 Stream 推送 ConnectionEvent
  Stream<ConnectionEvent> get connectionEventStream =>
      connectionController.stream;

  /// 建立连接（或启动监听）
  Future<bool> connect(Map<String, dynamic> config) async {
    try {
      // 只 await 一次 connectSub，避免重复调用
      final bool result = await connectSub(config);
      // 如果连接成功，通知上层
      if (result) {
        connectionController.add(
          ConnectionEvent(true, disconnectByRemote: false),
        );
      }
      return result;
    } catch (e, st) {
      // 连接失败也可以记录/通知（根据需要）
      debugPrint('DataSourceCommunicationBase.connect error: $e\n$st');
      // 不要关闭流，这里仅返回 false
      return false;
    }
  }

  @protected
  Future<bool> connectSub(Map<String, dynamic> config);

  /// 主动去断开/停止
  Future<void> disconnect() async {
    try {
      await disconnectSub();
    } finally {
      // 主动断开时发出事件
      connectionController.add(
        ConnectionEvent(
          false,
          reason: 'local_disconnect',
          disconnectByRemote: false,
        ),
      );
    }
  }

  @protected
  Future<void> disconnectSub();

  /// 是否已启动
  bool isConnected = false;

  /// 发送数据（对支持发送的实现）
  Future<void> send(List<int> data);

  String getDeviceName();

  int getDeviceCode();

  void dispose() {
    connectionController.close();
    streamController.close();
  }
}
