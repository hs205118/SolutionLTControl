import 'dart:async';
import 'dart:io';
import '../../data/datasources/communication/connection.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import '../../../../data/models/device_type.dart';

/// MultiCommManager：聚合多个 ICommManager，暴露统一 ConnectionData 流
class MultiCommManager {
  final List<ICommManager> _managers;
  final _controller = StreamController<ConnectionData>.broadcast();
  final List<StreamSubscription> _subs = [];

  List<ICommManager> get managers => _managers;

  MultiCommManager(this._managers);

  Stream<ConnectionData> get connectionDataStream => _controller.stream;

  Future<void> initAll(Map<String, dynamic> commonConfig) async {
    for (var m in _managers) {
      await m.init(commonConfig);
    }
  }

  Future<bool> addManager(ICommManager manager) async {
    _managers.add(manager);
    return await _startOne(manager);
  }

  Future<bool> disconnectManager(ICommManager manager) async {
    await manager.disconnect();
    manager.status = CommStatus.disconnectedAfterConnected;
    return true;
  }

  Future<bool> stopManager(ICommManager manager) async {
    manager.status = CommStatus.stoped;
    return true;
  }

  Future<bool> startManager(ICommManager manager) async {
    //此处要判断是不是仍然在连接状态
    var duration = const Duration(seconds: 5);
    sleep(duration);
    manager.status = CommStatus.connected;
    return true;
  }

  Future<bool> removeManager(ICommManager manager) async {
    return _managers.remove(manager);
  }

  List<ICommManager> getManager(DeviceType curType, CommStatus curStatus) {
    return _managers
        .where(
          (manager) =>
              manager.getDeviceType() == curType && manager.status == curStatus,
        )
        .toList();
  }

  bool isManagerConnected(ICommManager manager) {
    return true;
  }

  String getManagerDisplayName(ICommManager manager) {
    return "123";
  }

  Future<void> startAll() async {
    // 启动所有 managers，并监听它们的 onNewConnection
    for (var m in _managers) {
      await _startOne(m);
    }
  }

  Future<bool> _startOne(ICommManager m) async {
    print("m mmmmm");
    final sub = m.onNewConnection().listen((connection) {
      // 每个 connection 都有自己 bytesStream
      //每个连接连接成功后，则去订阅这个连接的数据流
      final bytesSub = connection.bytesStream.listen(
        (bytes) {
          print("new recv data:");
          print(bytes);
          _controller.add(
            ConnectionData(connectionId: connection.id, bytes: bytes),
          );
        },
        onError: (e) {
          print('connection ${connection.id} bytes error: $e');
        },
        onDone: () {
          // 可选：发一个空/结束事件
          // print('connection ${connection.id} closed');
        },
      );

      _subs.add(bytesSub);
    });
    bool bSuccess = await m.start();
    if (bSuccess == false) {
      return false;
    }

    _subs.add(sub);
    return true;
  }

  Future<void> stopAll() async {
    for (var sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();

    for (var m in _managers) {
      m.status = CommStatus.stoped;
    }
    await _controller.close();
  }
}
