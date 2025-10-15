import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/error_app.dart';
import 'core/utils/log.dart';
import 'presentation/pages/home_page.dart';
import 'services/communication/multi_comm_manager.dart';
import 'services/communication/parsers/protocol_parser.dart';
import 'services/data/data_processor.dart';
import 'services/data/data_pipeline.dart';
import 'config/theme_provider.dart';
import 'config/language_provider.dart';
import 'config/language_pack.dart';
import 'config/user_provider.dart';
import 'config/app_config.dart';
import 'services/data/data_database_storage.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  //runApp(MyAppBluetoothScan());
  //return;
  try {
    await Log.init(); // 初始化日志文件
    Log.d("调试日志", tag: "Init");

    await AppConfig.instance.init(); // 读取本地存储

    // 初始化语言提供者（需要在runApp之前初始化）
    final languageProvider = LanguageProvider();
    if (!await languageProvider.initialize()) {
      throw Exception("语言初始化失败");
    }

    final configProvider = ConfigProvider();
    if (!await configProvider.initialize()) {
      throw Exception("配置初始化失败");
    }

    final configStorageProvider = ConfigStorageProvider();
    await configStorageProvider.initialize();

    final multi = MultiCommManager([]);

    final pipeline = DataPipeline(
      multiManager: multi,
      protocolParser: SimpleProtocolParser(),
      processor: SimpleDataProcessor(
        storage: DatabaseDataStorage(),
        configStorageProvider: configStorageProvider,
      ),
      configProvider: configProvider,
    );

    // 启动管道（异步）
    pipeline.start();

    // 启动一个简单的 UI，用于查看部分统计（轮询读取内存）
    final ThemeProvider themeProvider = ThemeProvider();
    final UserProvider userProvider = UserProvider();

    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ConfigStorageProvider>.value(
            value: configStorageProvider,
          ),
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
          ChangeNotifierProvider<LanguageProvider>.value(
            value: languageProvider,
          ),
          ChangeNotifierProvider<ConfigProvider>.value(value: configProvider),
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
          ChangeNotifierProvider<SimpleDataProcessor>.value(
            value: pipeline.processor,
          ),
        ],
        child: AnimatedBuilder(
          animation: themeProvider,
          builder: (context, _) {
            return Consumer<LanguageProvider>(
              builder: (context, langProvider, _) {
                return MaterialApp(
                  debugShowCheckedModeBanner: false,
                  title: langProvider.translate('app_name'),
                  theme: themeProvider.theme,
                  home: HomePage(pipeline: pipeline),
                  // 设置应用的本地化
                  //locale: Locale(langProvider.getCurrentLocale()),
                );
              },
            );
          },
        ),
      ),
    );
  } catch (e) {
    runApp(ErrorApp(error: e.toString()));
  }
}
