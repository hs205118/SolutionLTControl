import 'dart:io';

import 'package:flutter/services.dart';

class WindowsWindowChannel {
  static const MethodChannel _channel =
      MethodChannel('solutionltcontrol/windows_window');

  static bool get isSupported => Platform.isWindows;

  static Future<void> minimize() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('minimize');
  }

  static Future<void> maximizeOrRestore() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('maximizeOrRestore');
  }

  static Future<void> close() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('close');
  }

  static Future<void> startDragging() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('startDragging');
  }

  static Future<bool> isMaximized() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('isMaximized') ?? false;
  }
}
