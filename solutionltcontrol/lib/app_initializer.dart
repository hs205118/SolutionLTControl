import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/app.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/core/di/injection.dart' as di;
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/custom_loading_animation.dart';
import 'package:solutionltcontrol/error_app.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/theme_provider.dart';
import 'package:solutionltcontrol/presentation/privacy/privacy_agreement_page.dart';

import 'config/download_language_provider.dart' show DownloadLanguageProvider;

/// 应用初始化加载页面
/// 这个 Widget 会在应用启动时立即显示，并负责执行异步的初始化任务。
class AppInitializer extends StatefulWidget {
  const AppInitializer({super.key});

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  String? _initializationError;

  @override
  void initState() {
    super.initState();
    // 延迟一点执行，确保 context 可用
    Future.delayed(Duration.zero, () {
      _initializeApp();
    });
  }

  Future<void> _showDebugDialog(String message) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Debug Trace'),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (context) => ErrorApp(error: message),
                ),
              );
            },
            child: const Text('Go to ErrorApp'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> clearAllPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  /// 检查隐私政策版本。
  /// 返回需要同意的版本号字符串（需要显示隐私页面），
  /// 或 null（无需显示，可以直接进入应用）。
  Future<String?> _checkPrivacyPolicy() async {
    final prefs = await SharedPreferences.getInstance();
    final localVersion = prefs.getString('privacy_policy_accepted_version');

    String? serverVersion;
    try {
      final url = '${AppConfig.instance.urlServer}/api/privacy/version';
      Log.i('[PrivacyCheck] Fetching privacy version from: $url');
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final text = utf8.decode(response.bodyBytes, allowMalformed: true);
        final trimmed = text.trimLeft();
        if (!trimmed.startsWith('{')) {
          Log.w(
              '[PrivacyCheck] Non-JSON response: ${_summarizeResponse(text)}');
          return localVersion == null ? 'unknown' : null;
        }
        final json = jsonDecode(text);
        if (json['Success'] == true && json['Version'] != null) {
          serverVersion = json['Version'].toString();
          Log.i(
              '[PrivacyCheck] Server privacy version: $serverVersion, local: $localVersion');
        }
      }
    } catch (e) {
      Log.w('[PrivacyCheck] Failed to fetch privacy version: $e');
    }

    // If we got a server version, compare with local
    if (serverVersion != null) {
      if (localVersion == null || localVersion != serverVersion) {
        return serverVersion;
      }
      // Versions match, no need to show privacy page
      return null;
    }

    // Network failed: if user previously agreed, let them through
    if (localVersion != null) {
      Log.i(
          '[PrivacyCheck] Network failed but user previously agreed (version: $localVersion), proceeding');
      return null;
    }

    // Network failed and user never agreed: show privacy page with "unknown" version
    Log.w(
        '[PrivacyCheck] Network failed and no prior agreement, showing privacy page');
    return 'unknown';
  }

  String _summarizeResponse(String text) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= 240) return normalized;
    return '${normalized.substring(0, 240)}...';
  }

  /// 执行所有应用启动前的异步任务。
  Future<void> _initializeApp() async {
    try {
      Log.i('应用初始化: 开始初始化依赖注入和服务');

      // 1. 执行依赖注入和所有服务的初始化。
      await di.configureDependencies();

      Log.i('应用初始化: 依赖注入完成');

      // 2. 检查隐私政策版本
      if (mounted) {
        final shouldShowPrivacy = await _checkPrivacyPolicy();
        if (!mounted) return;
        if (shouldShowPrivacy != null) {
          Log.i('应用初始化: 需要用户同意隐私政策，版本: $shouldShowPrivacy');
          final langProvider = GetIt.I<DownloadLanguageProvider>();
          final themeProvider = GetIt.I<ThemeProvider>();
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (context) => MultiProvider(
                providers: [
                  ChangeNotifierProvider.value(value: langProvider),
                  ChangeNotifierProvider.value(value: themeProvider),
                ],
                child: Consumer2<ThemeProvider, DownloadLanguageProvider>(
                  builder: (context, themeProv, langProv, child) {
                    return MaterialApp(
                      debugShowCheckedModeBanner: false,
                      title: langProv.translate('app_name'),
                      theme: themeProv.theme,
                      home: PrivacyAgreementPage(
                        serverPrivacyVersion: shouldShowPrivacy,
                      ),
                    );
                  },
                ),
              ),
            ),
          );
          return;
        }
      }

      // 3. 初始化成功后，跳转到主应用页面 (MyApp)。
      // 使用 pushReplacement 是为了防止用户可以按返回键回到这个加载页面。
      if (mounted) {
        Log.i('应用初始化: 跳转到主应用');
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const MyApp()),
        );
      }
    } on Exception catch (e, stackTrace) {
      await _showDebugDialog("Exception: $e");
      // 捕获具体的异常类型
      Log.e(
        '应用初始化失败: Exception',
        error: e,
        stackTrace: stackTrace,
      );
      _handleInitializationError(e.toString(), stackTrace);
    } on Error catch (e, stackTrace) {
      // 捕获 Dart 错误
      Log.e(
        '应用初始化失败: Error',
        error: e,
        stackTrace: stackTrace,
      );
      _handleInitializationError(e.toString(), stackTrace);
    } catch (e, stackTrace) {
      // 捕获所有其他类型的错误
      Log.e(
        '应用初始化失败: 未知错误',
        error: e,
        stackTrace: stackTrace,
      );
      _handleInitializationError(e.toString(), stackTrace);
    }
  }

  /// 处理初始化错误，显示错误信息并跳转到错误页面
  void _handleInitializationError(String error, StackTrace? stackTrace) {
    if (!mounted) return;

    setState(() {
      _initializationError = error;
    });

    // 延迟一小段时间，让用户看到错误信息
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => ErrorApp(
              error: '应用初始化失败\n\n$error',
            ),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final DownloadLanguageProvider? lang =
        GetIt.I.isRegistered<DownloadLanguageProvider>()
            ? GetIt.I<DownloadLanguageProvider>()
            : null; // 多语言提供者

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF0F2027),
                  Color(0xFF203A43),
                  Color(0xFF2C5364),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CoolerLoadingAnimation(),
              const SizedBox(height: 32),
              if (_initializationError == null)
                const SizedBox(
                  width: 36,
                  height: 36,
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    strokeWidth: 3,
                  ),
                )
              else
                const Icon(
                  Icons.error_outline,
                  color: Colors.red,
                  size: 48,
                ),
              const SizedBox(height: 24),
              Text(
                _initializationError ??
                    (lang?.translate('initializing') ?? 'Initializing...'),
                style: TextStyle(
                  color: _initializationError != null
                      ? Colors.red.shade300
                      : Colors.white,
                  fontSize: 18,
                  letterSpacing: 1.2,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
