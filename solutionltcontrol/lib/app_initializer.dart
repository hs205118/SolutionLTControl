import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/app.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/di/injection.dart' as di;
import 'package:solutionltcontrol/error_app.dart';

import 'config/download_language_provider.dart' show DownloadLanguageProvider;

/// 应用初始化加载页面
/// 这个 Widget 会在应用启动时立即显示，并负责执行异步的初始化任务。
class AppInitializer extends StatefulWidget {
  const AppInitializer({super.key});

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  @override
  void initState() {
    super.initState();
    // 在 Widget 初始化后，立即开始执行异步的初始化任务。
    _initializeApp();
  }

  /// 执行所有应用启动前的异步任务。
  Future<void> _initializeApp() async {
    try {
      // 1. 执行依赖注入和所有服务的初始化。
      await di.configureDependencies();

      //尝试登录
      if (GetIt.I.isRegistered<UserProvider>()) {
        await GetIt.I<UserProvider>().tryAutoLogin();
      }

      // 2. 初始化成功后，跳转到主应用页面 (MyApp)。
      // 使用 pushReplacement 是为了防止用户可以按返回键回到这个加载页面。
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const MyApp()),
        );
      }
    } catch (e) {
      // 3. 如果初始化过程中出现任何错误，则跳转到错误显示页面。
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => ErrorApp(error: e.toString()),
          ),
        );
      }
    }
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
              SizedBox(
                width: 160,
                height: 160,
                child: Image.asset('assets/images/loading.gif'),
              ),
              const SizedBox(height: 32),
              const SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  strokeWidth: 3,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                lang?.translate('initializing') ?? 'Initializing...',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
