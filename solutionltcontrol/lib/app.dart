import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/theme_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/di/injection.dart';
import 'package:solutionltcontrol/presentation/common/windows_title_bar.dart';
import 'package:solutionltcontrol/presentation/home_page.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';
import 'package:solutionltcontrol/services/sync/sync_service.dart';
import 'package:solutionltcontrol/core/utils/global_keys.dart';

import 'config/user_config_provider.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 使用 MultiProvider 来提供所有全局状态
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: sl<RunningSectionProvider>()),
        // 2. 在列表顶部添加这一行
        // 这会从服务定位器(sl)中获取 MultiCommManager 实例，并将其提供给 Widget 树
        //Provider<MultiCommManager>.value(value: sl<MultiCommManager>()),
        ChangeNotifierProvider.value(value: sl<MultiCommManager>()),
        // 从 Service Locator 获取已注册的 Provider 实例
        ChangeNotifierProvider.value(value: sl<ConfigStorageProvider>()),
        ChangeNotifierProvider.value(value: sl<ThemeProvider>()),
        ChangeNotifierProvider.value(value: sl<DownloadLanguageProvider>()),
        ChangeNotifierProvider.value(value: sl<DownloadConfigProvider>()),
        ChangeNotifierProvider.value(value: sl<UserProvider>()),
        ChangeNotifierProvider.value(value: sl<SimpleDataProcessor>()),
        ChangeNotifierProvider.value(value: sl<UserConfigProvider>()),
        ChangeNotifierProvider.value(value: sl<SyncService>()),
      ],
      // 使用 Consumer 来响应主题和语言的变化
      child: Consumer2<ThemeProvider, DownloadLanguageProvider>(
        builder: (context, themeProvider, langProvider, child) {
          return MaterialApp(
            navigatorKey: appNavigatorKey,
            scaffoldMessengerKey: appScaffoldMessengerKey,
            debugShowCheckedModeBanner: false,
            title: langProvider.translate('app_name'),
            theme: themeProvider.theme,
            builder: (context, child) => WindowsTitleBarFrame(
              child: child ?? const SizedBox.shrink(),
            ),
            // HomePage 不再需要手动传递 pipeline
            // 它可以通过 Provider.of<SimpleDataProcessor>(context) 获取所需服务
            home: const HomePage(),
          );
        },
      ),
    );
  }
}
