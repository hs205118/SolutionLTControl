import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'presentation/pages/home/home_page.dart';
import 'services/communication/multi_comm_manager.dart';
import 'services/communication/parsers/protocol_parser.dart';
import 'services/data/data_storage.dart';
import 'services/data/data_processor.dart';
import 'services/data/data_pipeline.dart';
import 'data/repositories/settings_repository_impl.dart';
import 'config/theme_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  //runApp(MyAppBluetoothScan());
  //return;

  final multi = MultiCommManager([]);
  final settingsRepo = SettingsRepositoryImpl("assets/config/config.json");

  final pipeline = DataPipeline(
    multiManager: multi,
    protocolParser: SimpleProtocolParser(),
    processor: SimpleDataProcessor(storage: MemoryDataStorage()),
    settingsRepository: settingsRepo,
  );

  // 启动管道（异步）
  pipeline.start();

  // 启动一个简单的 UI，用于查看部分统计（轮询读取内存）
  final ThemeProvider themeProvider = ThemeProvider();

  runApp(
    AnimatedBuilder(
      animation: themeProvider,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: themeProvider.theme,
          home: ChangeNotifierProvider<SimpleDataProcessor>.value(
            value: pipeline.processor,
            child: HomePage(themeProvider: themeProvider, pipeline: pipeline),
          ),
        );
      },
    ),
  );
}
