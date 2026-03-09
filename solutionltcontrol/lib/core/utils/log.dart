import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';

/// 日志工具类
class Log {
  static const int _maxBreadcrumbs = 80;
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
  static final List<String> _breadcrumbs = [];

  // 日志队列和写入控制
  static final List<String> _logQueue = [];
  static Timer? _flushTimer;
  static bool _isWriting = false;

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
      // 写入 UTF-8 BOM
      await _currentLogFile!.writeAsBytes(
        const [0xEF, 0xBB, 0xBF],
        mode: FileMode.write,
      );
    }

    // 启动定时刷新（每500ms或累积10条日志时写入）
    _flushTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _flushLogs();
    });
  }

  /// 关闭日志（app退出时调用）
  static Future<void> dispose() async {
    _flushTimer?.cancel();
    await _flushLogs(); // 确保所有日志都写入
  }

  /// 获取日志目录
  static Directory getLogDir() {
    return _logDir!;
  }

  /// 内部写文件方法 - 添加到队列
  static void _writeToFile(String level, dynamic message) {
    final time = DateTime.now().toIso8601String();
    final logLine = "[$time][$level] $message";

    _logQueue.add(logLine);

    // 如果队列积累了10条以上，立即触发写入
    if (_logQueue.length >= 10) {
      _flushLogs();
    }
  }

  /// 批量刷新日志到文件
  static Future<void> _flushLogs() async {
    if (_logQueue.isEmpty || _isWriting) return;

    // 防止并发写入
    _isWriting = true;

    try {
      if (_currentLogFile == null) await init();

      // 一次性取出所有待写入的日志
      final logsToWrite = List<String>.from(_logQueue);
      _logQueue.clear();

      // 批量写入
      final content = logsToWrite.join('\n') + '\n';
      await _currentLogFile!.writeAsString(
        content,
        mode: FileMode.append,
        encoding: utf8,
        flush: true, // 立即刷新到磁盘
      );
    } catch (e) {
      if (kDebugMode) {
        print('日志写入失败: $e');
      }
      // 写入失败的日志重新加入队列
      // _logQueue.insertAll(0, logsToWrite); // 可选：重试机制
    } finally {
      _isWriting = false;
    }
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
    final breadcrumbs = dumpBreadcrumbs(maxEntries: 12);
    _writeToFile(
      "ERROR",
      "[${tag ?? 'ERROR'}] $message | error=$error | stack=$stackTrace | breadcrumbs:\n$breadcrumbs",
    );
  }

  static void breadcrumb(dynamic message, {String tag = 'FLOW'}) {
    final time = DateFormat('HH:mm:ss.SSS').format(DateTime.now());
    final content = '[$time][$tag] $message';
    _breadcrumbs.add(content);
    if (_breadcrumbs.length > _maxBreadcrumbs) {
      _breadcrumbs.removeAt(0);
    }

    if (kDebugMode) {
      _logger.i('[BREADCRUMB][$tag] $message');
    }
    _writeToFile('BREADCRUMB', content);
  }

  static String dumpBreadcrumbs({int maxEntries = 20}) {
    if (_breadcrumbs.isEmpty) {
      return '无';
    }
    final start =
        _breadcrumbs.length > maxEntries ? _breadcrumbs.length - maxEntries : 0;
    return _breadcrumbs.sublist(start).join('\n');
  }

  /// 获取当前日志文件
  static File? getCurrentLogFile() => _currentLogFile;

  static String? getCurrentLogFilePath() => _currentLogFile?.path;

  /// 手动强制刷新日志（可选，用于关键节点）
  static Future<void> flush() async {
    await _flushLogs();
  }
}
