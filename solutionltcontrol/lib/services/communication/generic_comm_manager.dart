import 'dart:async';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/core/utils/log.dart';

import '../../data/datasources/communication/connection.dart';
import '../../data/datasources/communication/datasource_communication_base.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import 'communication_factory.dart';
import '../../data/models/device_type.dart';
import 'package:uuid/uuid.dart';

/// 通用通信管理器（基于工厂类）
class GenericCommManager extends ICommManager with CommStatusMixin {
  final Map<String, dynamic> _config;

  ///在连接的时候，把该对应的这个id传递过来
  ///用于后面推送的事件去关联具体哪个对象
  @protected
  final String deviceId;
  final _connController = StreamController<Connection>.broadcast();

  //对外暴露来自 data source 的连接事件流
  final _eventController = StreamController<ConnectionEvent>.broadcast();
  Stream<ConnectionEvent> get connectionEvents => _eventController.stream;
  StreamSubscription<ConnectionEvent>? _clientEventSub;

  DataSourceCommunicationBase? _client;

  ///当前的连接在restart的时候不用重新创建
  final DeviceType type;
  static const _uuid = Uuid();
  //显示的名字 如蓝牙设备名字
  String showName = '';

  GenericCommManager(
      {required this.type,
      required this.deviceId,
      required Map<String, dynamic> config,
      required this.showName,
      CommManagerUsage usage = CommManagerUsage.normalCollection})
      : _config = config {
    this.usage = usage;
  }

  @override
  Future<void> init(Map<String, dynamic> config) async {
    connectionId = _uuid.v4();
    _config.addAll(config);
  }

  @override
  String getShowName() {
    return showName;
  }

  dynamic getConfigValue(String key) {
    return _config[key];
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
  String getDeviceId() {
    return deviceId;
  }

  @override
  Future<bool> restart() async {
    return await start();
  }

  @override
  Future<bool> start() async {
    if (await isConnected()) {
      //已经连接了，再次连接只是推送一次连接成功的事件
      status = CommStatus.connected;
      return true;
    }
    // 通过工厂创建对应的数据源
    _client = CommunicationFactory.create(type);

    if (_client == null) {
      Log.e('创建通信数据源失败: type=$type');
      return false;
    }

    // 订阅 data source 的连接事件并转发到 manager 层
    try {
      await _clientEventSub?.cancel();
      _clientEventSub = _client!.connectionEventStream.listen(
        (ev) {
          // 转发事件
          _eventController.add(ev);
          // 根据事件更新 manager.status

          if (ev.connected == false) {
            if (ev.disconnectByRemote == true) {
              Log.i("收到远程断开消息: deviceId=$deviceId connectionId=$connectionId");
              //状态标记为停止，可以再去连接
              status = CommStatus.disconnectByRemote;
            } else {
              Log.i(
                  "收到用户主动断开消息: deviceId=$deviceId connectionId=$connectionId");
              //主动断开
              status = CommStatus.disconnectedAfterConnected;
            }
            try {
              _client = null;
              // 不关闭 _connController，允许后续重连继续 add 新连接
              //_connController.close();
              _clientEventSub?.cancel();
              _clientEventSub = null;
              // ignore: empty_catches
            } catch (ex) {}

            //其他资源先不释放
          } else if (ev.connected == true) {
            //连接成功
            Log.i("收到连接成功消息: deviceId=$deviceId connectionId=$connectionId");
            status = CommStatus.connected;
          }
          //其他的都是主动状态则暂时不在此处处理
        },
        onError: (e) {
          Log.e('[GenericCommManager] connectionEventStream error', error: e);
        },
      );
    } catch (e) {
      Log.e('[GenericCommManager] subscribe connectionEventStream failed',
          error: e);
    }

    bool ok = await _client!.connect(_config);
    if (!ok) {
      Log.e('GenericCommManager 启动失败: type=$type deviceId=$deviceId');
      return false;
    }

    //所有连接都重置，只是id不变化
    Connection connection = Connection(
      deviceId: deviceId,
      //为每个连接创建一个id
      connectionId: connectionId,
      bytesStream: _client!.dataStream,
      sendFn: _client!.send,
      disconnectFn: _client!.disconnect,
    );

    _connController.add(connection);

    return true;
  }

  @override
  Future<void> disconnect() async {
    //断开连接资源，但是对象保留因为要查看数据
    await _client?.disconnect();
    //其他的释放放到 _clientEventSub 收到断开消息那去处理
    //不然收不到断开消息
  }

  @override
  Stream<Connection> onNewConnection() => _connController.stream;

  @override
  Future<bool> isConnected() async {
    if (_client == null) {
      return false;
    }
    return _client!.isConnected;
  }

  @override
  Future<bool> startReceivingData() async {
    recvStatus = CommDataRecvStatus.recving;
    return true;
  }

  @override
  Future<bool> pauseReceivingData() async {
    recvStatus = CommDataRecvStatus.stopped;
    return true;
  }

  @override
  Future<bool> resumeReceivingData() async {
    recvStatus = CommDataRecvStatus.recving;
    return true;
  }

  void dispose() {
    try {
      _clientEventSub?.cancel();
    } catch (_) {}
    try {
      _connController.close();
    } catch (_) {}
    try {
      _eventController.close();
    } catch (_) {}
  }
}
