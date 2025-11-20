import 'dart:async';
import 'dart:math';
import 'package:solutionltcontrol/config/user_config_provider.dart';

import 'connection.dart';
import 'datasource_communication_base.dart';

/// 模拟通信数据源，定时发送假数据
class DataSourceCommunicationMock extends DataSourceCommunicationBase {
  Timer? _timer;
  String _deviceName = "";
  var _decimal = 0;
  //模拟40个数据包就断开
  int _nSimulateCount = 0;
  UserConfigProvider? userProvider;

  @override
  Future<bool> connectSub(Map<String, dynamic> config) async {
    final int curMtType = config['deviceCode'] ?? 0x1;
    final int curDtType = config['unitCode'] ?? 0x74;
    _deviceName = config['deviceName'] ?? 'Name';
    userProvider = config['userProvider'];

    final random = Random();
    _decimal = random.nextInt(4);

    if (userProvider != null && userProvider!.getUseLiteMode()) {
      // 轻量模式下，发送其他数据
      // 每 1 秒推送一个模拟数据包
      // 每秒发一个 [0xAA, 0x00, 0x01, 0xF4, 0x55] 代表值 = 500 / 100 = 5.0
      _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
        _nSimulateCount++;
        //模拟40个数据包就给UI推送断开操作
        //目前只是 发动机转速表  =>RPM 来测试这个逻辑
        if (curMtType == 0x01 && curDtType == 113 && _nSimulateCount > 10) {
          disconnectSub();
          connectionController.add(
            ConnectionEvent(
              false,
              reason: 'remote_disconnected',
              disconnectByRemote: true,
            ),
          );
          return;
        }
        final szData = <int>[
          0x1b,
          0x44,
          0x01,
          0x14,
          0x00,
          0x09,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4e,
          0x6f,
          0x2e,
          0x20,
          0x20,
          0x20,
          0x30,
          0x30,
          0x39,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4e,
          0x6f,
          0x3a,
          0x20,
          0x3d,
          0x20,
          0x30,
          0x30,
          0x30,
          0x31,
          0x0a,
          0x20,
          0x20,
          0x20,
          0x20,
          0x32,
          0x30,
          0x32,
          0x35,
          0x2f,
          0x30,
          0x39,
          0x2f,
          0x31,
          0x31,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x30,
          0x39,
          0x3a,
          0x30,
          0x37,
          0x3a,
          0x34,
          0x36,
          0x0a,
          0x57,
          0x65,
          0x69,
          0x67,
          0x68,
          0x74,
          0x3a,
          0x20,
          0x20,
          0x46,
          0x61,
          0x73,
          0x74,
          0x2f,
          0x20,
          0x20,
          0x41,
          0x20,
          0x20,
          0x20,
          0x20,
          0x54,
          0x3d,
          0x20,
          0x31,
          0x30,
          0x53,
          0x0a,
          0x1b,
          0x44,
          0x08,
          0x15,
          0x00,
          0x09,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x65,
          0x71,
          0x3d,
          0x20,
          0x35,
          0x34,
          0x2e,
          0x33,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x39,
          0x35,
          0x3d,
          0x20,
          0x35,
          0x31,
          0x2e,
          0x34,
          0x0a,
          0x1b,
          0x44,
          0x08,
          0x15,
          0x00,
          0x09,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x61,
          0x65,
          0x3d,
          0x20,
          0x36,
          0x34,
          0x2e,
          0x35,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x39,
          0x30,
          0x3d,
          0x20,
          0x35,
          0x31,
          0x2e,
          0x36,
          0x0a,
          0x1b,
          0x44,
          0x08,
          0x15,
          0x00,
          0x09,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x53,
          0x44,
          0x3d,
          0x20,
          0x30,
          0x32,
          0x2e,
          0x33,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x35,
          0x30,
          0x3d,
          0x20,
          0x35,
          0x32,
          0x2e,
          0x38,
          0x0a,
          0x1b,
          0x44,
          0x08,
          0x15,
          0x00,
          0x09,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x4d,
          0x61,
          0x78,
          0x3d,
          0x20,
          0x36,
          0x32,
          0x2e,
          0x30,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x31,
          0x30,
          0x3d,
          0x20,
          0x35,
          0x36,
          0x2e,
          0x30,
          0x0a,
          0x1b,
          0x44,
          0x08,
          0x15,
          0x00,
          0x09,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x6d,
          0x69,
          0x6e,
          0x3d,
          0x20,
          0x35,
          0x31,
          0x2e,
          0x32,
          0x20,
          0x20,
          0x20,
          0x20,
          0x20,
          0x4c,
          0x35,
          0x3d,
          0x20,
          0x35,
          0x38,
          0x2e,
          0x36,
          0x0a
        ];
        streamController.add(szData);
      });
    } else {
// 每 1 秒推送一个模拟数据包
      // 每秒发一个 [0xAA, 0x00, 0x01, 0xF4, 0x55] 代表值 = 500 / 100 = 5.0
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        _nSimulateCount++;
        //模拟40个数据包就给UI推送断开操作
        //目前只是 发动机转速表  =>RPM 来测试这个逻辑
        if (curMtType == 0x01 && curDtType == 113 && _nSimulateCount > 10) {
          disconnectSub();
          connectionController.add(
            ConnectionEvent(
              false,
              reason: 'remote_disconnected',
              disconnectByRemote: true,
            ),
          );
          return;
        }
        final fakePacket = generateMockPacket(curMtType, curDtType);
        streamController.add(fakePacket);
      });
    }

    return true;
  }

  @override
  String getDeviceName() {
    return _deviceName;
  }

  List<int> generateMockPacket(int mtype, int dtype) {
    final random = Random();

    // 1. 起始字节 + 长度
    final header = [0x10, 0x08];

    // 2. 产品代码 (MtypeCode)
    //final mtype = 0x1; // + random.nextInt(4);

    // 3. 功能代码 (DtypeCode)
    //final dtype = 0x74;

    // 4. 5位测量值 (0x0–0x9)
    final digits = List<int>.generate(5, (_) => random.nextInt(10));

    // 5. 小数点/符号 (0–6)
    final decimal = _decimal;

    // 6. 构造数据区
    final dataBytes = [mtype, dtype, ...digits, decimal];

    // 7. 计算累加和 (header + data)
    int calcChecksum = 0;
    // 从索引 1 开始，到最后一个元素（不包括末尾的校验位）
    for (int i = 1; i < header.length; i++) {
      calcChecksum = (calcChecksum + header[i]) & 0xFF; // 每步都截断到 byte
    }
    for (int i = 0; i < dataBytes.length; i++) {
      calcChecksum = (calcChecksum + dataBytes[i]) & 0xFF; // 每步都截断到 byte
    }

    // 8. 完整包
    final packet = [...header, ...dataBytes, calcChecksum];

    return packet;
  }

  @override
  Future<void> disconnectSub() async {
    isConnected = false;
    _timer?.cancel();
    streamController.close();
  }

  @override
  Future<void> send(List<int> data) async {}

  @override
  void dispose() {
    try {
      super.dispose();
    } catch (_) {}
  }
}
