import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'connection.dart';
import 'datasource_communication_base.dart';

class WindowsSerialPortApi {
  static const MethodChannel _method =
      MethodChannel('solutionltcontrol/windows_serial');

  static Future<List<String>> listPorts() async {
    if (!Platform.isWindows) return const [];
    final result = await _method.invokeListMethod<String>('listPorts');
    return (result ?? const []).toList()..sort(_comparePortNames);
  }

  static int _comparePortNames(String a, String b) {
    final number = RegExp(r'\d+').firstMatch(a)?.group(0);
    final otherNumber = RegExp(r'\d+').firstMatch(b)?.group(0);
    final ai = int.tryParse(number ?? '');
    final bi = int.tryParse(otherNumber ?? '');
    if (ai != null && bi != null) return ai.compareTo(bi);
    return a.compareTo(b);
  }
}

class DataSourceCommunicationWindowsSerial extends DataSourceCommunicationBase {
  static const MethodChannel _method =
      MethodChannel('solutionltcontrol/windows_serial');
  static const EventChannel _events =
      EventChannel('solutionltcontrol/windows_serial_events');
  static final Stream<dynamic> _eventStream =
      _events.receiveBroadcastStream().asBroadcastStream();

  StreamSubscription<dynamic>? _eventSub;
  String _portName = '';
  int _baudRate = 2400;

  @override
  Future<bool> connectSub(Map<String, dynamic> config) async {
    if (!Platform.isWindows) return false;
    _portName = (config['portName'] ?? config['port'] ?? '').toString();
    _baudRate = int.tryParse('${config['baudRate'] ?? 2400}') ?? 2400;
    if (_portName.trim().isEmpty) return false;

    final dataBits = int.tryParse('${config['dataBits'] ?? 8}') ?? 8;
    final stopBits = int.tryParse('${config['stopBits'] ?? 1}') ?? 1;
    final parity = (config['parity'] ?? 'none').toString();

    await _eventSub?.cancel();
    _eventSub = _eventStream.listen(
      (event) {
        if (event is! Map) return;
        if (event['port']?.toString() != _portName) return;

        final bytes = event['bytes'];
        if (bytes is Uint8List) {
          streamController.add(bytes.toList());
          return;
        }
        if (bytes is List) {
          streamController.add(bytes.cast<int>());
          return;
        }

        if (event['event'] == 'disconnected' && isConnected) {
          isConnected = false;
          connectionController.add(
            ConnectionEvent(
              false,
              reason: event['reason']?.toString(),
              disconnectByRemote: event['remote'] == true,
            ),
          );
        }
      },
      onError: (error) {
        if (isConnected) {
          isConnected = false;
          connectionController.add(
            ConnectionEvent(
              false,
              reason: error.toString(),
              disconnectByRemote: true,
            ),
          );
        }
      },
    );

    try {
      final ok = await _method.invokeMethod<bool>('connect', {
            'portName': _portName,
            'baudRate': _baudRate,
            'dataBits': dataBits,
            'stopBits': stopBits,
            'parity': parity,
          }) ??
          false;
      if (!ok) {
        await _eventSub?.cancel();
        _eventSub = null;
      }
      return ok;
    } catch (_) {
      await _eventSub?.cancel();
      _eventSub = null;
      rethrow;
    }
  }

  @override
  Future<void> disconnectSub() async {
    if (Platform.isWindows && _portName.isNotEmpty) {
      await _method.invokeMethod<void>('disconnect', {'portName': _portName});
    }
    await _eventSub?.cancel();
    _eventSub = null;
  }

  @override
  Future<void> send(List<int> data) async {
    if (!Platform.isWindows || _portName.isEmpty) return;
    await _method.invokeMethod<void>('write', {
      'portName': _portName,
      'data': Uint8List.fromList(data),
    });
  }

  @override
  String getDeviceName() => _portName;
}
