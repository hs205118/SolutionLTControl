import 'package:flutter/material.dart';

/// 全局导航键，用于在没有 Context 的地方（如全局错误捕获）显示弹窗
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// 全局 ScaffoldMessenger，用于在服务层没有页面 Context 时显示提示
final GlobalKey<ScaffoldMessengerState> appScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
