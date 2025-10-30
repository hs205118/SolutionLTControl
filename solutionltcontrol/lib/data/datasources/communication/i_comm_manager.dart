import 'dart:async';
import 'package:solutionltcontrol/data/models/parsed_data.dart';

import 'connection.dart';
import '../../models/device_type.dart';
import 'package:uuid/uuid.dart';

enum CommStatus {
  connected, // 已连接了
  stoped, // 停止，没有断开等待重新运行
  disconnectedAfterConnected, // 连接后断开，连接断开了但是保留资源用于显示数据
}

/// 一个 CommManager 的抽象 — 管理若干连接（可能 0 或多）
abstract class ICommManager {
  /// 当前状态
  CommStatus get status;
  set status(CommStatus value);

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

  //为每一个对象创建一个guid
  String connectionId = const Uuid().v4();

  //存储一个最新的数据包，方便后面返回code等信息
  // ignore: avoid_init_to_null
  ParsedData? _lastPacket = null;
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

  /// 如果该 manager 有向外统一事件（例如 server 层整合），也可以提供
  /// Stream<ConnectionData> get aggregatedData;
  ///
}

mixin CommStatusMixin on ICommManager {
  CommStatus _status = CommStatus.stoped;

  @override
  CommStatus get status => _status;

  @override
  set status(CommStatus value) => _status = value;
}
