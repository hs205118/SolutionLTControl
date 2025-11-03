import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/theme_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';

Future<void> applyUserScope() async {
  debugPrint("应用用户作用域配置...");

  final sl = GetIt.I;

  final userConfig = sl<UserConfigProvider>();
  final lang = sl<DownloadLanguageProvider>();
  final theme = sl<ThemeProvider>();
  final cfgPack = sl<DownloadConfigProvider>();

  //final userConfig = context.read<UserConfigProvider>();
  //final lang = context.read<DownloadLanguageProvider>();
  //final theme = context.read<ThemeProvider>();
  //final cfgPack = context.read<DownloadConfigProvider>();

  // 3) 应用语言（复用你现有的“从 userConfig 取语言码”的逻辑）
  final langCode = userConfig.getLanguageCode();
  await lang.changePackage(
    langCode,
    userConfig,
    //强制刷新因为DownlaodConfigProvider没有继承自UserAwareProvider不会刷新
    //但是UserConfigProvider改变了会导致LanguageCode改变了但是这个对象没有被修改
    true,
  );

  // 4) 应用主题（从用户配置读取索引，默认 0）
  final int themeIndex = (userConfig.getThemeIndex());
  theme.setTheme(themeIndex);

  // 5) 重新加载该用户的配置包（可选）
  final cfgCode = userConfig.getLanguageCode();
  try {
    await cfgPack.changePackage(
      cfgCode,
      userConfig,
      //强制刷新因为DownlaodConfigProvider没有继承自UserAwareProvider不会刷新
      //但是UserConfigProvider改变了会导致LanguageCode改变了但是这个对象没有被修改
      true,
    ); // 若无此方法，可用 reload() 并在内部按当前用户作用域取数据
  } catch (_) {}
}
