import 'package:flutter/material.dart';
import 'package:solutionltcontrol/app_initializer.dart';

void main() async {
  // 确保 Flutter 绑定已初始化，这对于在 runApp 之前调用原生代码是必需的。
  WidgetsFlutterBinding.ensureInitialized();

  // 立即运行一个 MaterialApp，其主页是我们的 AppInitializer。
  // AppInitializer 将负责显示加载 UI 并处理异步初始化，从而避免白屏。
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: AppInitializer(),
    ),
  );
}
