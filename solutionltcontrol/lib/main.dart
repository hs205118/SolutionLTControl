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
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'services/database/app_database.dart';

import 'dart:io';
import 'data/entity/data_collection_classification_entity.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  //runApp(MyAppBluetoothScan());
  //return;
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  print("111");
  final db = AppDatabase();
  print("2222");
  // 插入数据
  //await db.insertDataCollectionClassification(
  //  DataCollectionClassificationEntity(uid: 'uuid1', name: '分类1', userId: 1),
  //);
  print("33333");
  // 查询数据
  final classifications = await db.getDataCollectionClassifications(
    where: 'userId = ?',
    whereArgs: [1],
  );
  print("4444");
  print("xxx" + classifications[0].uid.toString());
  // 更新数据
  //await db.updateDataCollectionClassification(entity);

  // 删除数据
  //await db.deleteDataCollectionClassification('uuid1');

  //print('xxxxx2：' + packets.length.toString());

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
