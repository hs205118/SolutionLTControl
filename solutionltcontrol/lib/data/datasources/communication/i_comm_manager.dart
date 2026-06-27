import 'dart:async';
import 'package:solutionltcontrol/data/models/parsed_data.dart';

import 'connection.dart';
import '../../models/device_type.dart';
import 'package:uuid/uuid.dart';

enum CommManagerUsage {
  /// 普通扫描、采集、报告链路使用。
  normalCollection,

  /// 精简采集专用连接，数据进入原始数据采集链路。
  liteCollection,

  /// 数据巡检专用连接。
  inspection,

  /// 数据看板本地连接专用，不能进入普通 DataPipeline。
  monitorBoardLocal,
}

enum CommStatus {
  // 已连接了但是不接收数据，收到的数据包直接丢弃
  connected,
  // 被远程连接的设备断开了，这边能够重新连接
  disconnectByRemote,
  disconnectedAfterConnected, // 连接后断开，连接断开了但是保留资源用于显示数据
}

enum CommDataRecvStatus {
  ///等待开始
  waitStart,
  //接收中
  recving,
  //暂停了
  stopped,
}

/// 一个 CommManager 的抽象 — 管理若干连接（可能 0 或多）
abstract class ICommManager {
  /// 当前状态
  CommStatus get status;
  set status(CommStatus value);

  CommDataRecvStatus get recvStatus;
  set recvStatus(CommDataRecvStatus value);

  /// 初始化（例如传入配置）
  Future<void> init(Map<String, dynamic> config);

  /// 启动（建立连接或监听）
  Future<bool> start();

  /// 重启（如果是停止状态则重新连接）
  Future<bool> restart();

  /// 停止（释放资源）
  Future<void> disconnect();

  /// 当有新连接时，返回 Connection 对象流（每个 Connection 表示一个 client）
  /// 注意：Connection.bytesStream 是该连接的原始 bytes 流
  Stream<Connection> onNewConnection();

  ///对应的设备类型
  DeviceType getDeviceType();

  ///获取设备名字
  String? getDeviceName();

  //有时候这个连接其实已经断开了或者正常
  //true: 可用，false:不可用
  Future<bool> isConnected();

  /// 当前 manager 的用途，用于隔离普通采集与数据看板本地连接。
  CommManagerUsage usage = CommManagerUsage.normalCollection;

  //为每一个对象创建一个guid
  String connectionId = const Uuid().v4();

  ConnectionData? _lastConnectionData;
  ConnectionData? getLastConnectionData() {
    return _lastConnectionData;
  }

  void setLastConnectionData(ConnectionData value) {
    _lastConnectionData = value;
  }

  //存储一个最新的数据包，方便后面返回code等信息
  ParsedData? _lastPacket;
  ParsedData? getLastPacket() {
    return _lastPacket;
  }

  void setLastPacket(ParsedData value) {
    _lastPacket = value;
  }

  int getConfigDeviceCode() {
    if (_lastPacket == null) {
      return -1;
    }
    return _lastPacket!.mtypeCode;
  }

  ///在连接的时候，把该对应的这个id传递过来
  ///用于后面推送的事件去关联具体哪个对象
  String getDeviceId();

  String getShowName();

  /// 如果该 manager 有向外统一事件（例如 server 层整合），也可以提供
  /// Stream<ConnectionData> get aggregatedData;
  ///
  Future<bool> startReceivingData();

  Future<bool> pauseReceivingData();

  Future<bool> resumeReceivingData();

  ///数据采集是否已经保存了
  bool dataCollectionHaveSaved = false;

  /// 精简采集当前测量对应的原始数据记录ID。
  String? activeRawDataCollectionRecordId;
}

mixin CommStatusMixin on ICommManager {
  //我只要创建了这个对象就是默认已经连接成功了
  CommStatus _status = CommStatus.connected;

  @override
  CommStatus get status => _status;

  @override
  set status(CommStatus value) => _status = value;

  CommDataRecvStatus _recvStatus = CommDataRecvStatus.waitStart;

  @override
  CommDataRecvStatus get recvStatus => _recvStatus;

  @override
  set recvStatus(CommDataRecvStatus value) => _recvStatus = value;
}
