import 'package:flutter/material.dart';
import 'package:solutionltcontrol/app.dart';
import 'package:solutionltcontrol/core/di/injection.dart' as di;
import 'package:solutionltcontrol/error_app.dart';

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
    // 在初始化完成前，始终显示一个居中的加载指示器。
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 20),
            Text('正在初始化...', style: TextStyle(fontSize: 16)),
          ],
        ),
      ),
    );
  }
}
