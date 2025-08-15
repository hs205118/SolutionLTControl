import 'dart:async';
import '../../data/datasources/communication/connection.dart';
import '../../data/datasources/communication/i_comm_manager.dart';

class MockMultiSourceManager implements ICommManager {
  final List<String> deviceIds;
  final Duration interval;
  final List<StreamController<List<int>>> _controllers = [];
  bool _running = false;

  MockMultiSourceManager({
    required this.deviceIds,
    this.interval = const Duration(seconds: 1),
  });

  @override
  Future<void> init(Map<String, dynamic> config) async {
    // nothing for mock
  }

  @override
  Future<void> start() async {
    _running = true;
    // create controllers and start timers
    for (var id in deviceIds) {
      final ctrl = StreamController<List<int>>.broadcast();
      _controllers.add(ctrl);

      // start timer to emit mock packets
      Timer.periodic(interval, (t) {
        if (!_running) {
          t.cancel();
          return;
        }
        // Example packet: [0xAA, high, mid, low, 0x55]
        final value = (100 + t.tick + id.hashCode % 50) % 1000; // variable
        final b1 = (value >> 16) & 0xFF;
        final b2 = (value >> 8) & 0xFF;
        final b3 = value & 0xFF;
        final packet = [0xAA, b1, b2, b3, 0x55];
        ctrl.add(packet);
        //print(b3);
      });
    }
  }

  @override
  Stream<Connection> onNewConnection() async* {
    for (int i = 0; i < deviceIds.length; i++) {
      final id = deviceIds[i];
      final ctrl = _controllers[i];
      yield Connection(
        id: 'mock:$id',
        bytesStream: ctrl.stream,
        sendFn: (bytes) async {
          print('mock:$id sent ${bytes.length} bytes');
        },
        disconnectFn: () async {
          await ctrl.close();
        },
      );
    }
  }

  @override
  Future<void> stop() async {
    _running = false;
    for (var c in _controllers) {
      await c.close();
    }
    _controllers.clear();
  }
}
