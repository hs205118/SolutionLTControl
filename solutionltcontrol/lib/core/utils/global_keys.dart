import 'package:flutter/material.dart';

/// 全局导航键，用于在没有 Context 的地方（如全局错误捕获）显示弹窗
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
