import 'dart:async';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/models/inspection_data_append_event.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';

import '../../data/datasources/communication/connection.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import '../../../../data/models/device_type.dart';

/// MultiCommManager：聚合多个 ICommManager，暴露统一 ConnectionData 流
///
/// 修改时间：2026-07-14  修改原因：补充三端数据链路阅读说明，不修改流转逻辑。
/// GenericCommManager 已把蓝牙/串口等平台差异隐藏成 Connection；本类再把多个
/// Connection 的 bytesStream 统一转换为 ConnectionData。connectionId 用于把
/// 数据分片准确关联回某一次连接，deviceId 用于关联页面中的采集设备。统一流
/// 随后同时供普通 DataPipeline 和本地看板 LocalConnectionTab 订阅。
class MultiCommManager extends ChangeNotifier {
  final List<ICommManager> _managers;
  final _controller = StreamController<ConnectionData>.broadcast();
  final List<StreamSubscription> _subs = [];
  // 新增：为每个 manager 只保留一个连接订阅，防止重复 listen
  final Map<ICommManager, StreamSubscription> _connSubs = {};

  List<ICommManager> get managers => _managers;

  MultiCommManager(this._managers);

  Stream<ConnectionData> get connectionDataStream => _controller.stream;

  // 巡检数据追加事件流
  final _inspectionDataController =
      StreamController<InspectionDataAppendEvent>.broadcast();
  Stream<InspectionDataAppendEvent> get onInspectionDataAppend =>
      _inspectionDataController.stream;

  // 发布巡检数据追加事件（由 SimpleDataProcessor 调用）
  void notifyInspectionDataAppend(InspectionDataAppendEvent event) {
    _inspectionDataController.add(event);
  }

  Future<void> initAll(Map<String, dynamic> commonConfig) async {
    for (var m in _managers) {
      await m.init(commonConfig);
    }
  }

  // 添加一个新的 manager 并启动它,第一次启动
  Future<bool> addManager(ICommManager manager) async {
    _managers.add(manager);
    bool bSuccess = await _startOne(manager, false);
    if (bSuccess) {
      notifyListeners();
      return true;
    }
    //如果启动失败，不仅要移除，还要清理连接
    _managers.remove(manager);

    // 建议添加：尝试断开底层连接
    try {
      await manager.disconnect(); // 确保底层蓝牙也断开
    } catch (e) {
      Log.e('清理失败的连接时出错', error: e);
    }
    return false;
  }

  Future<bool> removeManager(ICommManager manager) async {
    try {
      await manager.disconnect();
    } catch (e) {
      Log.e('移除连接时断开设备失败', error: e);
    }
    final connSub = _connSubs.remove(manager);
    if (connSub != null) {
      await connSub.cancel();
      _subs.remove(connSub);
    }
    final removed = _managers.remove(manager);
    if (removed) notifyListeners();
    return removed;
  }

  // 移除并断开一个 manager,完全断开,但是状态修改为disconnectedAfterConnected
  //这个连接不能被再次连接，只能重新add一个新的连接
  //只用于_managers中去维系UI还可以显示这一次连接过的设备
  Future<bool> disconnectManager(ICommManager manager) async {
    await manager.disconnect();
    //不修改状态，等底层抛出断开的消息 (但是如果被远程断开了再去主动断开就会导致收不到消息)
    manager.status = CommStatus.disconnectedAfterConnected;
    notifyListeners();
    return true;
  }

  //只是停止连接，数据其实还是在接收，只是接收后直接丢弃了
  //所以只用修改状态
  Future<bool> stopManager(ICommManager manager) async {
    //如果是主动去停止连接，数据其实还是在接收，只是接收后直接丢弃了
    //所以只用修改状态
    manager.recvStatus = CommDataRecvStatus.stopped;
    notifyListeners();
    return true;
  }

  /// 重新启动一个 manager（如果是停止状态则重新连接）
  Future<bool> restartManager(ICommManager manager) async {
    //如果是停止状态，则可以去重新启动
    //可能有两种可能：
    //1.之前是主动停止的，则其实只是需要修改下状态(如果我主动断开[虚假断开]又被动断开了需要处理下)
    //2.之前是远端断开的，则需要再次去真实连接
    //去再次执行连接操作，有可能这个连接还是正常的，则直接丢连接成功的消息
    if (await _startOne(manager, true)) {
      //等底层抛出连接成功的消息
      //manager.status = CommStatus.connected;
      notifyListeners();
      return true;
    } else {
      return false;
    }
  }

  List<ICommManager> getManager(DeviceType curType, CommStatus curStatus) {
    return _managers
        .where(
          (manager) =>
              manager.getDeviceType() == curType && manager.status == curStatus,
        )
        .toList();
  }

  ///获取状态为 连接/停止 状态的设备
  List<ICommManager> getManagerNotDisconnect() {
    return _managers
        .where(
          (manager) => manager.status != CommStatus.disconnectedAfterConnected,
        )
        .toList();
  }

  Future<void> startAll() async {
    // 启动所有 managers，并监听它们的 onNewConnection
    for (var m in _managers) {
      await _startOne(m, false);
    }
  }

  Future<bool> _startOne(ICommManager m, bool bRestart) async {
    //如果当前是连接状态，则直接返回true，不去重复连接
    //被断开可能存在两个情况：
    //1.直接主动断开：这个时候，状态被改为了disconnectedAfterConnected，对于这个连接不会再触发这个启动函数，所以没关系
    //2.用户主动暂停，只是改了状态，连接其实还是存在的，这个connect状态其实还是true的不去主动连接
    //3. 远端断开：这个时候，这个isConnected其实是false的，需要重新连接
    //4. 用户主动暂停，只是改了状态，但是暂停的时候，被远程断开，这个isConnected也是false的，需要重新连接
    if (await m.isConnected() == true) {
      //return true;
    }
    //先把这个对象以前创建的订阅都取消掉
    //暂时好像也没必要取消，这个只用于后面的release

    //否则开始执行连接
    // 如果还没有为该 manager 订阅，则创建一次订阅；已订阅则跳过
    if (!_connSubs.containsKey(m)) {
      final sub = m.onNewConnection().listen((connection) {
        // 修改时间：2026-07-14  修改原因：标出原始字节从连接层进入统一流水线的位置。
        // 每个 connection 都有自己的 bytesStream。这里不拼帧、不改 bytes，只附加
        // deviceId/connectionId 后发布；协议解析器需要按 connectionId 分别维护缓冲区，
        // 否则多个并行蓝牙/串口连接的数据会被错误拼接。
        final bytesSub = connection.bytesStream.listen(
          (bytes) {
            _controller.add(
              ConnectionData(
                  deviceId: connection.deviceId,
                  connectionId: connection.connectionId,
                  bytes: bytes),
            );
          },
          onError: (e) {
            Log.e('connection ${connection.connectionId} bytes error',
                error: e);
          },
          onDone: () {
            // 可选：发一个空/结束事件
            // print('connection ${connection.id} closed');
          },
        );

        _subs.add(bytesSub);
      });
      // 记录该 manager 的连接订阅，且加入统一回收列表
      _connSubs[m] = sub;
      _subs.add(sub);
    } else {
      Log.i(
          'onNewConnection already subscribed for manager: $m, skip duplicate.');
    }
    bool bSuccess = bRestart ? (await m.restart()) : (await m.start());
    if (bSuccess == false) {
      return false;
    }
    return true;
  }

  Future<void> stopAll() async {
    Log.i("MultiCommManager.stopAll called");
    /*
    
    for (var sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();

    for (var m in _managers) {
      //不对
      //m.status = CommStatus.disconnectByRemote;
    }
    await _controller.close();
    */
  }

  //存储一个最新的数据包，用于后面去获取设备名字 code等信息
  bool setManagerLastPacket(ParsedData packet) {
    //找到connectionId对象并存储packet对象
    var curMgr = getManagerByConnectionId(packet.connectionId);
    if (curMgr == null) {
      return false;
    }
    curMgr.setLastPacket(packet);
    return true;
  }

  ICommManager? getManagerByConnectionId(String connectionId) {
    try {
      return _managers.firstWhere((m) => m.connectionId == connectionId);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> dispose() async {
    await _inspectionDataController.close();
    // ...existing code...
    super.dispose();
  }
}
