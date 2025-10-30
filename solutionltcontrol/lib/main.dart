import 'package:flutter/material.dart';
import 'package:solutionltcontrol/app.dart';
import 'package:solutionltcontrol/core/di/injection.dart' as di;
import 'package:solutionltcontrol/error_app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // 一行代码完成所有服务的初始化和注册
    await di.configureDependencies();

    // 运行应用
    runApp(const MyApp());
  } catch (e) {
    runApp(ErrorApp(error: e.toString()));
  }
}
