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
///
/// 修改时间：2026-07-14  修改原因：补充三端数据链路阅读说明，不修改通信逻辑。
/// 手机端与电脑端共用本 Flutter 通信层。页面创建 manager 后，[start] 根据
/// [DeviceType] 选择蓝牙、串口等具体数据源；底层数据源产生的原始字节流不会在
/// 本类解析，而是被包装进 [Connection]，继续交给 [MultiCommManager] 汇总。
/// 因此阅读采集链路时，本类是“物理连接 -> 原始 bytes”的边界。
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
    // 修改时间：2026-07-14  修改原因：说明手机/电脑端原始数据入口。
    // 工厂根据 type 创建平台通信实现：手机通常来自蓝牙通知，电脑端可来自
    // 串口/蓝牙。此处只建立连接并接收原始字节，不识别 11 字节测量协议。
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
    // dataStream 是采集设备送来的原始字节分片。一个分片可能不足一帧，也可能
    // 同时包含多帧；拆包、粘包和校验工作由后面的 SimpleProtocolParser 完成。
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
    final previous = recvStatus;
    recvStatus = CommDataRecvStatus.recving;
    _logReceiveStatusChange(previous, 'startReceivingData');
    return true;
  }

  @override
  Future<bool> pauseReceivingData() async {
    final previous = recvStatus;
    recvStatus = CommDataRecvStatus.stopped;
    _logReceiveStatusChange(previous, 'pauseReceivingData');
    return true;
  }

  @override
  Future<bool> resumeReceivingData() async {
    final previous = recvStatus;
    recvStatus = CommDataRecvStatus.recving;
    _logReceiveStatusChange(previous, 'resumeReceivingData');
    return true;
  }

  void _logReceiveStatusChange(
    CommDataRecvStatus previous,
    String reason,
  ) {
    if (previous == recvStatus) return;
    Log.i(
      '[CommState] recvStatus: ${previous.name} -> ${recvStatus.name}, '
      'reason=$reason, deviceId=${getDeviceId()}, '
      'connectionId=$connectionId, usage=${usage.name}',
    );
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
