import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';

import 'connection.dart';
import 'datasource_communication_base.dart';

/// TCP 客户端数据源
class DataSourceCommunicationSocketClient extends DataSourceCommunicationBase {
  Socket? _socket;
  final _controller = StreamController<List<int>>.broadcast();
  bool _connected = false;

  @override
  Stream<List<int>> get dataStream => _controller.stream;

  //向UI推送连接，断开状态
  @override
  // TODO: implement connectionEventStream
  Stream<ConnectionEvent> get connectionEventStream =>
      throw UnimplementedError();

  @override
  Future<bool> connectSub(Map<String, dynamic> config) async {
    final String host = config['host'] ?? '127.0.0.1';
    final int port = config['port'] ?? 8080;

    try {
      _socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 20),
      ); // 设置最大连接时长 20 秒
      _connected = true;

      _socket!.listen(
        (data) {
          debugPrint("xxxxxxxx");
          debugPrint(data.toString());
          _controller.add(data);
        },
        onError: (error) {
          debugPrint('Socket error: $error');
          disconnect();
        },
        onDone: () {
          debugPrint('Socket closed by server');
          disconnect();
        },
      );

      debugPrint('已连接到服务器 $host:$port');
      return true;
    } catch (e) {
      debugPrint('连接失败: $e');
      return false;
    }
  }

  @override
  String getDeviceName() {
    return "ssocket";
  }

  @override
  Future<void> disconnectSub() async {
    _connected = false;
    await _socket?.close();
    _socket = null;
    await _controller.close();
  }

  @override
  bool get isConnected => _connected;

  /// 发送数据
  @override
  Future<void> send(List<int> data) async {
    if (_socket != null && _connected) {
      _socket!.add(data);
    } else {
      debugPrint('未连接，无法发送数据');
    }
  }
}
