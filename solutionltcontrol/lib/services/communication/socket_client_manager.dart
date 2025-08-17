import 'dart:async';
import '../../data/datasources/communication/connection.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import '../../data/datasources/communication/socket_client_datasource.dart';

class SocketClientManager implements ICommManager {
  final SocketClientDataSource _client = SocketClientDataSource();
  final _connController = StreamController<Connection>.broadcast();

  final Map<String, dynamic> _config;

  SocketClientManager(this._config);

  @override
  Future<void> init(Map<String, dynamic> config) async {
    _config.addAll(config);
  }

  @override
  Future<void> start() async {
    bool ok = await _client.connect(_config);
    if (!ok) {
      print('SocketClientManager 启动失败');
      return;
    }

    // 包装成 Connection
    final conn = Connection(
      id: _config['id'] ?? 'socketClient',
      bytesStream: _client.dataStream,
      sendFn: _client.send,
      disconnectFn: _client.disconnect,
    );
    // 只发 Connection
    _connController.add(conn);
  }

  @override
  Future<void> stop() async {
    await _client.disconnect();
    await _connController.close();
  }

  /// 外部订阅新连接
  /// 不在这个类里面订阅数据流，直接在外部去监听connection的bytesStream
  @override
  Stream<Connection> onNewConnection() => _connController.stream;
}
