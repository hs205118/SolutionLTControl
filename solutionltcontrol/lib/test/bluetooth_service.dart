import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

final serviceUuid = Guid("12345678-1234-5678-1234-56789abcdef0");
final txUuid = Guid("12345678-1234-5678-1234-56789abcdef1"); // notify
final rxUuid = Guid("12345678-1234-5678-1234-56789abcdef2"); // write

class MyAppTestBluetooth extends StatelessWidget {
  const MyAppTestBluetooth({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BLE 客户端',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      home: const BleHomePage(),
    );
  }
}

class BleHomePage extends StatefulWidget {
  const BleHomePage({super.key});
  @override
  State<BleHomePage> createState() => _BleHomePageState();
}

class _BleHomePageState extends State<BleHomePage> {
  BluetoothDevice? device;
  BluetoothCharacteristic? txChar; // notify
  BluetoothCharacteristic? rxChar; // write
  StreamSubscription<List<int>>? _notifySub;
  final _log = <String>[];
  bool _scanning = false;
  final _input = TextEditingController();

  void _append(String s) {
    setState(() => _log.insert(0, "${DateTime.now().toIso8601String()}  $s"));
  }

  Future<void> _ensurePermissions() async {
    // Android 12+ 蓝牙权限
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse, // 某些机型仍要求定位
    ].request();
  }

  Future<void> _scanAndConnect() async {
    await _ensurePermissions();
    if (_scanning) return;
    setState(() => _scanning = true);
    _append("开始扫描包含服务 $serviceUuid 的设备...");

    await FlutterBluePlus.startScan(
      timeout: const Duration(seconds: 8),
      withServices: [serviceUuid],
    );

    final completes = Completer<void>();

    final sub = FlutterBluePlus.scanResults.listen(
      (results) async {
        for (final r in results) {
          if (r.advertisementData.serviceUuids.contains(serviceUuid)) {
            _append(
              "发现目标设备：${r.device.platformName} (${r.device.remoteId.str})",
            );
            await FlutterBluePlus.stopScan();
            await _connect(r.device);
            completes.complete();
            break;
          }
        }
      },
      onError: (e) {
        _append("扫描错误：$e");
        completes.complete();
      },
    );

    await completes.future;
    await sub.cancel();
    setState(() => _scanning = false);
  }

  Future<void> _connect(BluetoothDevice d) async {
    device = d;
    _append("连接中...");
    await device!.connect(
      timeout: const Duration(seconds: 10),
      autoConnect: false,
    );
    _append("已连接，发现服务...");
    final services = await device!.discoverServices();

    BluetoothCharacteristic? tx;
    BluetoothCharacteristic? rx;

    for (final s in services) {
      if (s.uuid == serviceUuid) {
        for (final c in s.characteristics) {
          if (c.uuid == txUuid &&
              (c.properties.notify || c.properties.indicate)) {
            tx = c;
          } else if (c.uuid == rxUuid &&
              (c.properties.write || c.properties.writeWithoutResponse)) {
            rx = c;
          }
        }
      }
    }

    if (tx == null || rx == null) {
      _append("未找到目标特征，断开连接");
      await device!.disconnect();
      device = null;
      return;
    }

    txChar = tx;
    rxChar = rx;

    await txChar!.setNotifyValue(true);
    _notifySub?.cancel();
    _notifySub = txChar!.value.listen((data) {
      final text = utf8.decode(data, allowMalformed: true);
      _append("收到: $text");
    });

    _append("服务/特征就绪：可收发");
    setState(() {});
  }

  Future<void> _send(String text) async {
    if (rxChar == null) return;
    final bytes = utf8.encode(text);
    await rxChar!.write(
      bytes,
      withoutResponse: rxChar!.properties.writeWithoutResponse,
    );
    _append("发送: $text");
  }

  @override
  void dispose() {
    _notifySub?.cancel();
    device?.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = device != null;
    return Scaffold(
      appBar: AppBar(title: const Text("BLE 客户端 (Flutter)")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                ElevatedButton(
                  onPressed: connected ? null : _scanAndConnect,
                  child: Text(
                    connected ? "已连接" : (_scanning ? "扫描中..." : "扫描并连接"),
                  ),
                ),
                const SizedBox(width: 12),
                if (connected)
                  ElevatedButton(
                    onPressed: () async {
                      await device!.disconnect();
                      setState(() {
                        device = null;
                        txChar = null;
                        rxChar = null;
                      });
                      _append("已断开连接");
                    },
                    child: const Text("断开"),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: "要发送的命令，例如 READ_TEMP",
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: connected ? () => _send(_input.text) : null,
                  child: const Text("发送"),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                reverse: true,
                itemCount: _log.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) => Text(_log[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
