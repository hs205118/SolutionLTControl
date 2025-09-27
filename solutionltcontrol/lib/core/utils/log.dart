import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';

/// 日志工具类
class Log {
  static final Logger _logger = Logger(
    printer: PrettyPrinter(
      methodCount: 2,
      errorMethodCount: 5,
      lineLength: 80,
      colors: true,
      printEmojis: true,
      printTime: true,
    ),
  );

  static File? _logFile;

  /// 初始化日志文件（在 app 启动时调用一次）
  static Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory(); // App 私有目录
    final filePath = "${dir.path}/app_log.txt";
    _logFile = File(filePath);

    if (!(await _logFile!.exists())) {
      await _logFile!.create(recursive: true);
    }
  }

  /// 内部写文件方法
  static Future<void> _writeToFile(String level, dynamic message) async {
    if (_logFile == null) return;
    final time = DateTime.now().toIso8601String();
    final logLine = "[$time][$level] $message\n";
    await _logFile!.writeAsString(logLine, mode: FileMode.append);
  }

  static void d(dynamic message, {String? tag}) {
    if (kDebugMode) {
      _logger.d("[${tag ?? 'DEBUG'}] $message");
    }
    _writeToFile("DEBUG", "[${tag ?? 'DEBUG'}] $message");
  }

  static void i(dynamic message, {String? tag}) {
    if (kDebugMode) {
      _logger.i("[${tag ?? 'INFO'}] $message");
    }
    _writeToFile("INFO", "[${tag ?? 'INFO'}] $message");
  }

  static void w(dynamic message, {String? tag}) {
    if (kDebugMode) {
      _logger.w("[${tag ?? 'WARN'}] $message");
    }
    _writeToFile("WARN", "[${tag ?? 'WARN'}] $message");
  }

  static void e(
    dynamic message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (kDebugMode) {
      _logger.e(
        "[${tag ?? 'ERROR'}] $message",
        error: error,
        stackTrace: stackTrace,
      );
    }
    _writeToFile(
      "ERROR",
      "[${tag ?? 'ERROR'}] $message | error=$error | stack=$stackTrace",
    );
  }
}
