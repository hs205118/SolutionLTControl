import 'dart:async';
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
      final fakePacket = [0xAA, 0x00, 0x01, 0xF4, 0x55];
      _controller.add(fakePacket);
    });
    return true;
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
