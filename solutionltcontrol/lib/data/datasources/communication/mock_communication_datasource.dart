import 'dart:async';
import 'dart:math';
import 'base_communication_datasource.dart';

/// 模拟通信数据源，定时发送假数据
class MockCommunicationDataSource implements BaseCommunicationDataSource {
  final _controller = StreamController<List<int>>.broadcast();
  Timer? _timer;
  bool _connected = false;

  @override
  Stream<List<int>> get dataStream => _controller.stream;

  @override
  Future<bool> connect(Map<String, dynamic> config) async {
    _connected = true;
    // 每 1 秒推送一个模拟数据包
    // 每秒发一个 [0xAA, 0x00, 0x01, 0xF4, 0x55] 代表值 = 500 / 100 = 5.0
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final fakePacket = generateMockPacket();
      _controller.add(fakePacket);
    });
    return true;
  }

  List<int> generateMockPacket() {
    final random = Random();

    // 1. 起始字节 + 长度
    final header = [0x10, 0x08];

    // 2. 产品代码 (MtypeCode)
    final mtype = 10 + random.nextInt(4);

    // 3. 功能代码 (DtypeCode)
    final dtype = 0x12;

    // 4. 5位测量值 (0x0–0x9)
    final digits = List<int>.generate(5, (_) => random.nextInt(10));

    // 5. 小数点/符号 (0–6)
    final decimal = random.nextInt(7);

    // 6. 构造数据区
    final dataBytes = [mtype, dtype, ...digits, decimal];

    // 7. 计算累加和 (header + data)
    final sum = [...header, ...dataBytes].reduce((a, b) => a + b) & 0xFF;

    // 8. 完整包
    final packet = [...header, ...dataBytes, sum];

    return packet;
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _timer?.cancel();
    _controller.close();
  }

  @override
  bool get isConnected => _connected;

  @override
  Future<void> send(List<int> data) async {}
}
