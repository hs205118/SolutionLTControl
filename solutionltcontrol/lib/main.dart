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
import 'config/language_provider.dart';
import 'config/user_provider.dart';
import 'config/app_config.dart';

import 'services/database/app_database.dart';

import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  //runApp(MyAppBluetoothScan());
  //return;

  final database = AppDatabase();

  // 插入数据收集记录
  await database.insertDataCollectionRecord(
    DataCollectionRecordEntityCompanion(
      uid: Value('record_uid_001'),
      dataCollectionClassificationUId: Value('classification_uid_001'),
    ),
  );
  print('xxxxx1');

  // 查询相关数据包
  final packets = await database.getDataCollectionPacketsByRecordUId(
    'record_uid_001',
  );
  print('xxxxx2：' + packets.length.toString());

  await AppConfig.instance.init(); // 读取本地存储

  // 初始化语言提供者（需要在runApp之前初始化）
  final languageProvider = LanguageProvider();
  await languageProvider.initialize();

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
  final UserProvider userProvider = UserProvider();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<LanguageProvider>.value(value: languageProvider),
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
                home: HomePage(
                  themeProvider: themeProvider,
                  pipeline: pipeline,
                ),
                // 设置应用的本地化
                locale: Locale(langProvider.getCurrentLocale()),
              );
            },
          );
        },
      ),
    ),
  );
}
