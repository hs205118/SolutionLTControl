import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:solutionltcontrol/app_initializer.dart';
import 'package:solutionltcontrol/core/utils/global_keys.dart';
import 'package:solutionltcontrol/core/utils/log.dart';

void main() async {
  // 使用 runZonedGuarded 捕获所有未处理的异常
  runZonedGuarded(
    () async {
      // 确保 Flutter 绑定已初始化，这对于在 runApp 之前调用原生代码是必需的。
      WidgetsFlutterBinding.ensureInitialized();

      // 捕获所有 Flutter 框架错误
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
        Log.e(
          '应用框架错误',
          error: details.exception,
          stackTrace: details.stack,
        );
        _showErrorDialog(details.exception, details.stack);
      };

      // 捕获异步错误
      PlatformDispatcher.instance.onError = (error, stack) {
        Log.e(
          '未捕获的异步错误',
          error: error,
          stackTrace: stack,
        );
        _showErrorDialog(error, stack);
        return true; // 返回 true 表示已处理错误
      };

      // 立即运行一个 MaterialApp，其主页是我们的 AppInitializer。
      // AppInitializer 将负责显示加载 UI 并处理异步初始化，从而避免白屏。
      runApp(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: AppInitializer(),
        ),
      );
    },
    (error, stack) {
      // 记录未被其他方式捕获的错误
      Log.e(
        '全局未捕获错误',
        error: error,
        stackTrace: stack,
      );
      _showErrorDialog(error, stack);
    },
  );
}

String _buildErrorDetails(Object error, StackTrace? stackTrace) {
  final stackSummary = stackTrace == null
      ? '无'
      : stackTrace
          .toString()
          .split('\n')
          .where((line) => line.trim().isNotEmpty)
          .take(12)
          .join('\n');
  final logPath = Log.getCurrentLogFilePath() ?? '未初始化';

  return '异常信息:\n$error\n\n最近上下文:\n${Log.dumpBreadcrumbs(maxEntries: 20)}\n\n堆栈摘要:\n$stackSummary\n\n日志文件:\n$logPath';
}

void _showErrorDialog(Object error, [StackTrace? stackTrace]) {
  // 使用 addPostFrameCallback 确保在构建完成后显示对话框，避免在构建过程中调用 setState
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = appNavigatorKey.currentContext;
    if (context != null) {
      final detailsText = _buildErrorDetails(error, stackTrace);
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Error'),
          content: SingleChildScrollView(
            child: SelectableText(detailsText),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: detailsText));
              },
              child: const Text('复制详情'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  });
}
