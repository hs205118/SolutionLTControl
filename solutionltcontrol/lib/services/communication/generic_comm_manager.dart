import 'dart:async';
import '../../data/datasources/communication/connection.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import '../../data/datasources/communication/base_communication_datasource.dart';
import 'communication_factory.dart';
import '../../data/models/device_type.dart';
import 'package:uuid/uuid.dart';

/// 通用通信管理器（基于工厂类）
class GenericCommManager extends ICommManager with CommStatusMixin {
  final Map<String, dynamic> _config;
  final _connController = StreamController<Connection>.broadcast();
  BaseCommunicationDataSource? _client;

  final DeviceType type;
  final _uuid = Uuid();

  GenericCommManager({required this.type, required Map<String, dynamic> config})
    : _config = config;

  @override
  Future<void> init(Map<String, dynamic> config) async {
    _config.addAll(config);
  }

  @override
  DeviceType getDeviceType() {
    return type;
  }

  @override
  String? getDeviceName() {
    return _client?.getDeviceName();
  }

  @override
  int getDeviceCode() {
    var vValue = _client?.getDeviceCode();
    return vValue ?? 0;
  }

  @override
  Future<bool> start() async {
    // 通过工厂创建对应的数据源
    _client = CommunicationFactory.create(type);

    if (_client == null) {
      print('创建通信数据源失败');
      return false;
    }

    bool ok = await _client!.connect(_config);
    if (!ok) {
      print('GenericCommManager 启动失败');
      return false;
    }

    final conn = Connection(
      //为每个连接创建一个id
      id: _uuid.v4(),
      bytesStream: _client!.dataStream,
      sendFn: _client!.send,
      disconnectFn: _client!.disconnect,
    );

    _connController.add(conn);

    return true;
  }

  @override
  Future<void> disconnect() async {
    //断开连接资源，但是对象保留因为要查看数据
    await _client?.disconnect();
    await _connController.close();
  }

  @override
  Stream<Connection> onNewConnection() => _connController.stream;
}
