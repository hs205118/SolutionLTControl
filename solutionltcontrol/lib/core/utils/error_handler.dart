import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/services/api/auth_expiration.dart';

/// 错误处理工具类
/// 提供统一的错误处理和用户友好的错误消息
class ErrorHandler {
  /// 安全执行异步操作，捕获所有错误
  ///
  /// [operation] 要执行的操作
  /// [operationName] 操作名称，用于日志记录
  /// [onError] 错误回调（可选）
  /// [defaultValue] 出错时返回的默认值（可选）
  /// [showUserError] 是否向用户显示错误（默认true）
  static Future<T?> safeExecute<T>({
    required Future<T> Function() operation,
    required String operationName,
    Function(dynamic error, StackTrace stackTrace)? onError,
    T? defaultValue,
    bool showUserError = false,
  }) async {
    try {
      return await operation();
    } on Exception catch (e, stackTrace) {
      Log.e(
        '[$operationName] 发生异常',
        error: e,
        stackTrace: stackTrace,
      );
      onError?.call(e, stackTrace);
      return defaultValue;
    } on Error catch (e, stackTrace) {
      Log.e(
        '[$operationName] 发生错误',
        error: e,
        stackTrace: stackTrace,
      );
      onError?.call(e, stackTrace);
      return defaultValue;
    } catch (e, stackTrace) {
      Log.e(
        '[$operationName] 发生未知错误',
        error: e,
        stackTrace: stackTrace,
      );
      onError?.call(e, stackTrace);
      return defaultValue;
    }
  }

  /// 安全执行同步操作
  static T? safeExecuteSync<T>({
    required T Function() operation,
    required String operationName,
    Function(dynamic error, StackTrace stackTrace)? onError,
    T? defaultValue,
  }) {
    try {
      return operation();
    } on Exception catch (e, stackTrace) {
      Log.e(
        '[$operationName] 发生异常',
        error: e,
        stackTrace: stackTrace,
      );
      onError?.call(e, stackTrace);
      return defaultValue;
    } on Error catch (e, stackTrace) {
      Log.e(
        '[$operationName] 发生错误',
        error: e,
        stackTrace: stackTrace,
      );
      onError?.call(e, stackTrace);
      return defaultValue;
    } catch (e, stackTrace) {
      Log.e(
        '[$operationName] 发生未知错误',
        error: e,
        stackTrace: stackTrace,
      );
      onError?.call(e, stackTrace);
      return defaultValue;
    }
  }

  /// 获取用户友好的错误消息（支持多语言）
  static String getUserFriendlyMessage(dynamic error, BuildContext? context) {
    if (error == null) {
      return context != null
          ? context.read<DownloadLanguageProvider>().translate('error.unknown')
          : 'Unknown error';
    }

    final String errorStr = error.toString();

    if (error is AuthExpiredException ||
        errorStr.contains(authExpiredMessage)) {
      return authExpiredMessage;
    }

    // 获取翻译键
    String translationKey;

    // 网络相关错误
    if (errorStr.contains('SocketException') ||
        errorStr.contains('TimeoutException') ||
        errorStr.contains('Connection')) {
      translationKey = 'error.network_failed';
    }
    // 数据库相关错误
    else if (errorStr.contains('Database') ||
        errorStr.contains('SQLite') ||
        errorStr.contains('sql')) {
      translationKey = 'error.database_failed';
    }
    // 权限相关错误
    else if (errorStr.contains('Permission') ||
        errorStr.contains('权限') ||
        errorStr.contains('denied')) {
      translationKey = 'error.permission_denied';
    }
    // 文件相关错误
    else if (errorStr.contains('FileSystemException') ||
        errorStr.contains('File not found')) {
      translationKey = 'error.file_operation_failed';
    }
    // 蓝牙相关错误
    else if (errorStr.contains('Bluetooth') || errorStr.contains('BLE')) {
      translationKey = 'error.bluetooth_failed';
    }
    // 服务器错误
    else if (errorStr.contains('500') ||
        errorStr.contains('502') ||
        errorStr.contains('503') ||
        errorStr.contains('504')) {
      translationKey = 'error.server_error';
    }
    // HTTP 401 错误
    else if (errorStr.contains('401')) {
      translationKey = 'error.auth_failed';
    }
    // HTTP 403 错误
    else if (errorStr.contains('403')) {
      translationKey = 'error.access_denied';
    }
    // HTTP 404 错误
    else if (errorStr.contains('404')) {
      translationKey = 'error.not_found';
    }
    // 解析错误
    else if (errorStr.contains('FormatException') ||
        errorStr.contains('JSON') ||
        errorStr.contains('parse')) {
      translationKey = 'error.parse_error';
    }
    // 默认错误消息
    else {
      final shortError =
          errorStr.length > 100 ? '${errorStr.substring(0, 100)}...' : errorStr;
      return context != null
          ? '${context.read<DownloadLanguageProvider>().translate('error.operation_failed')}: $shortError'
          : 'Operation failed: $shortError';
    }

    // 返回翻译后的消息
    if (context != null) {
      return context.read<DownloadLanguageProvider>().translate(translationKey);
    }
    return errorStr;
  }

  /// 显示错误消息 SnackBar
  static void showErrorSnackBar(
    BuildContext context,
    dynamic error, {
    String? customMessage,
    Duration duration = const Duration(seconds: 2),
  }) {
    final message = customMessage ?? getUserFriendlyMessage(error, context);

    if (!context.mounted) return;

    final lang = context.read<DownloadLanguageProvider>();

    // 清除所有之前的消息，防止堆积
    ScaffoldMessenger.of(context).clearSnackBars();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: GestureDetector(
          onTap: () {}, // 防止点击穿透
          child: MouseRegion(
            onEnter: (_) {
              // 鼠标进入时，隐藏当前并重新显示（重置倒计时）
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              Future.delayed(const Duration(milliseconds: 100), () {
                if (context.mounted) {
                  showErrorSnackBar(context, error,
                      customMessage: customMessage,
                      duration: const Duration(days: 1)); // 设置超长时间
                }
              });
            },
            onExit: (_) {
              // 鼠标移出时，隐藏当前并重新显示正常倒计时
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              Future.delayed(const Duration(milliseconds: 100), () {
                if (context.mounted) {
                  showErrorSnackBar(context, error,
                      customMessage: customMessage, duration: duration);
                }
              });
            },
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
        backgroundColor: Colors.red.shade700,
        duration: duration,
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: lang.translate('common.close'),
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  /// 显示成功消息 SnackBar
  static void showSuccessSnackBar(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 1),
  }) {
    if (!context.mounted) return;

    // 清除所有之前的消息，防止堆积
    ScaffoldMessenger.of(context).clearSnackBars();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: GestureDetector(
          onTap: () {}, // 防止点击穿透
          child: MouseRegion(
            onEnter: (_) {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              Future.delayed(const Duration(milliseconds: 100), () {
                if (context.mounted) {
                  showSuccessSnackBar(context, message,
                      duration: const Duration(days: 1));
                }
              });
            },
            onExit: (_) {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              Future.delayed(const Duration(milliseconds: 100), () {
                if (context.mounted) {
                  showSuccessSnackBar(context, message, duration: duration);
                }
              });
            },
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
        backgroundColor: Colors.green.shade700,
        duration: duration,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// 显示警告消息 SnackBar
  static void showWarningSnackBar(
    BuildContext context,
    String message, {
    Duration duration = const Duration(milliseconds: 1500),
  }) {
    if (!context.mounted) return;

    // 清除所有之前的消息，防止堆积
    ScaffoldMessenger.of(context).clearSnackBars();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: GestureDetector(
          onTap: () {}, // 防止点击穿透
          child: MouseRegion(
            onEnter: (_) {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              Future.delayed(const Duration(milliseconds: 100), () {
                if (context.mounted) {
                  showWarningSnackBar(context, message,
                      duration: const Duration(days: 1));
                }
              });
            },
            onExit: (_) {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              Future.delayed(const Duration(milliseconds: 100), () {
                if (context.mounted) {
                  showWarningSnackBar(context, message, duration: duration);
                }
              });
            },
            child: Row(
              children: [
                const Icon(Icons.warning_outlined, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
        backgroundColor: Colors.orange.shade700,
        duration: duration,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// 显示错误对话框
  static Future<void> showErrorDialog(
    BuildContext context,
    dynamic error, {
    String? title,
    String? customMessage,
    VoidCallback? onRetry,
  }) async {
    if (!context.mounted) return;

    final lang = context.read<DownloadLanguageProvider>();
    final message = customMessage ?? getUserFriendlyMessage(error, context);
    final dialogTitle = title ?? lang.translate('common.error');

    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Text(dialogTitle),
          ],
        ),
        content: Text(message),
        actions: [
          if (onRetry != null)
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                onRetry();
              },
              child: Text(lang.translate('common.retry')),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(lang.translate('common.confirm')),
          ),
        ],
      ),
    );
  }

  /// 包装 Widget 构建方法，捕获构建错误
  static Widget safeBuild({
    required Widget Function() builder,
    Widget? errorWidget,
    String? errorMessage,
    BuildContext? context,
  }) {
    try {
      return builder();
    } catch (e, stackTrace) {
      Log.e(
        'Widget 构建错误',
        error: e,
        stackTrace: stackTrace,
      );

      String displayMessage = errorMessage ?? 'Display error';
      if (context != null && errorMessage == null) {
        displayMessage = context
            .read<DownloadLanguageProvider>()
            .translate('error.display_error');
      }

      return errorWidget ??
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 48, color: Colors.red.shade700),
                const SizedBox(height: 16),
                Text(
                  displayMessage,
                  style: TextStyle(color: Colors.red.shade700),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          );
    }
  }
}
