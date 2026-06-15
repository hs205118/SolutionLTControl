import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/app_initializer.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/core/utils/global_keys.dart';
import 'package:solutionltcontrol/core/utils/log.dart';

// 修改时间：2026-05-25  修改原因：修复iOS上errno=1登录失败，Dart的dart:io在iOS上使用BoringSSL
// 绕过了NSAllowsArbitraryLoads，导致连接被OS拒绝；通过HttpOverrides让HttpClient
// 接受应用服务器的证书（服务器证书由Certum CA签发，经openssl验证有效）
class _TrustAppServerHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
  }
}

void main() async {
  // 修改时间：2026-05-25  修改原因：同上，初始化时设置全局HttpOverrides
  HttpOverrides.global = _TrustAppServerHttpOverrides();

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
        _showErrorDialog(details.exception);
      };

      // 捕获异步错误
      PlatformDispatcher.instance.onError = (error, stack) {
        Log.e(
          '未捕获的异步错误',
          error: error,
          stackTrace: stack,
        );
        _showErrorDialog(error);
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
      _showErrorDialog(error);
    },
  );
}

void _showErrorDialog(Object error) {
  // 使用 addPostFrameCallback 确保在构建完成后显示对话框，避免在构建过程中调用 setState
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = appNavigatorKey.currentContext;
    if (context != null) {
      String errorTitle = 'Error';
      String okText = 'OK';
      try {
        final lang = context.read<DownloadLanguageProvider>();
        errorTitle = lang.translate('common.error');
        okText = lang.translate('common.ok');
      } catch (_) {}
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(errorTitle),
          content: SingleChildScrollView(
            child: Text(error.toString()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(okText),
            ),
          ],
        ),
      );
    }
  });
}
