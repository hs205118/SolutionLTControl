import 'dart:convert';
import 'dart:io';
import 'package:intl/intl.dart';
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
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
    ),
  );
  static Directory? _logDir;
  static File? _currentLogFile;

  /// 初始化日志文件（在 app 启动时调用一次）
  static Future<void> init() async {
    _logDir ??= await getApplicationDocumentsDirectory();
    _logDir = Directory("${_logDir!.path}/logs");

    if (!await _logDir!.exists()) {
      await _logDir!.create(recursive: true);
    }

    final now = DateTime.now();
    final formatted = DateFormat('yyyyMMdd_HHmmss').format(now);
    _currentLogFile = File("${_logDir!.path}/app_log_$formatted.txt");

    if (!await _currentLogFile!.exists()) {
      //await _currentLogFile!.create(recursive: true);
      // 写入 UTF-8 BOM，便于 Windows 记事本自动识别编码
      await _currentLogFile!.writeAsBytes(const [
        0xEF,
        0xBB,
        0xBF,
      ], mode: FileMode.write);
    }
  }

  /// 获取日志目录
  static Directory getLogDir() {
    if (_logDir == null) throw Exception("LogManager 未初始化");
    return _logDir!;
  }

  /// 内部写文件方法
  static Future<void> _writeToFile(String level, dynamic message) async {
    if (_currentLogFile == null) await init();
    final time = DateTime.now().toIso8601String();
    final logLine = "[$time][$level] $message\n";

    await _currentLogFile!.writeAsString(
      logLine,
      mode: FileMode.append,
      encoding: utf8,
    );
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

  /// 获取当前日志文件
  static File? getCurrentLogFile() => _currentLogFile;
}
