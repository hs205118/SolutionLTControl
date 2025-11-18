import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/services/api/api_client.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:solutionltcontrol/services/sync/data_sync_service.dart';
import 'package:solutionltcontrol/services/sync/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../config/app_config.dart';
import '../../config/download_config_provider.dart';
import '../../config/config_storage_provider.dart';
import '../../config/download_language_provider.dart';
import '../../config/theme_provider.dart';
import '../../config/user_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../services/communication/parsers/protocol_parser.dart';
import '../../services/data/data_database_storage.dart';
import '../../services/data/data_pipeline.dart';
import '../../services/data/data_processor.dart';
import '../utils/log.dart';
//import '../../services/communication/communication_manager.dart';
//import '../../services/data/data_processor.dart';
//import '../../data/datasources/local/data_local_datasource.dart';
//import '../../data/repositories/data_repository_impl.dart';
//import '../../domain/repositories/data_repository.dart';

final GetIt sl = GetIt.instance;

void registerSyncService(String? userName) {
  if (sl.isRegistered<SyncService>()) {
    sl.unregister<SyncService>();
  }
  sl.registerSingleton<SyncService>(SyncService(
    database: sl<AppDatabase>(),
    apiClient: sl<ApiClient>(),
    userName: userName,
  ));
}

Future<void> configureDependencies() async {
  // -------------------
  // 1. 核心初始化任务 (按顺序执行)
  // -------------------
  await Log.init();
  Log.d("Service Locator: Initialization started.", tag: "DI");

  // 仅在桌面平台使用 ffi 实现并设置为默认 factory
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi; // 全局生效，务必在第一次 DB 访问前设置
  }

  await AppConfig.instance.init();
  sl.registerSingleton<AppConfig>(AppConfig.instance);
  Log.d("AppConfig initialized and registered.", tag: "DI");

  final runningSectionProvider = RunningSectionProvider();
  sl.registerSingleton<RunningSectionProvider>(runningSectionProvider);

  // -------------------
  // 2. 注册服务和 Provider (从底层到上层)
  // -------------------
  final userProvider = UserProvider();
  final configStorageProvider = ConfigStorageProvider();
  final userConfigProvider = UserConfigProvider();
  final multiCommManager = MultiCommManager([]);

  // 注册监听者
  userProvider.registerWatcher(configStorageProvider);
  userProvider.registerWatcher(userConfigProvider);

  // 初始化
  await userProvider.tryAutoLogin();
  await configStorageProvider.initialize();
  await userConfigProvider.initialize();

  sl.registerSingleton<UserConfigProvider>(userConfigProvider);
  // 配置存储 Provider (有异步初始化，所以先创建再注册)
  sl.registerSingleton<ConfigStorageProvider>(configStorageProvider);
  sl.registerSingleton<UserProvider>(userProvider);

  // 外部依赖 & 核心服务
  sl.registerLazySingleton<MultiCommManager>(() => multiCommManager);
  sl.registerLazySingleton<DatabaseDataStorage>(() => DatabaseDataStorage());
  sl.registerLazySingleton<ProtocolParser>(() => SimpleProtocolParser());

  // 数据处理器 (依赖于其他服务)
  sl.registerLazySingleton<SimpleDataProcessor>(
    () => SimpleDataProcessor(
        storage: sl<DatabaseDataStorage>(),
        configStorageProvider: sl<ConfigStorageProvider>(),
        userProvider: userProvider,
        runningSectionProvider: runningSectionProvider,
        multiCommManager: multiCommManager,
        userConfigProvider: userConfigProvider),
  );

  // 其他需要异步初始化的 Provider
  final languageProvider = DownloadLanguageProvider();
  await languageProvider.initialize(userConfigProvider);
  //设置当前程序语言
  await languageProvider.changePackage(
    userConfigProvider.getLanguageCode(),
    userConfigProvider,
    false,
  );
  sl.registerSingleton<DownloadLanguageProvider>(languageProvider);

  final configProvider = DownloadConfigProvider();
  await configProvider.initialize(userConfigProvider);
  //设置当前程序语言
  await configProvider.changePackage(
    userConfigProvider.getConfigLanguageCode(),
    userConfigProvider,
    false,
  );
  sl.registerSingleton<DownloadConfigProvider>(configProvider);

  // 无需异步初始化的 Provider
  sl.registerLazySingleton<ThemeProvider>(() => ThemeProvider());

  // -------------------
  // 3. 注册并启动数据管道 (DataPipeline)
  // -------------------
  // 由于 DataPipeline 需要在启动时就开始工作，我们在这里直接创建它
  // 并调用 start() 方法。我们也可以将它注册，以便在需要时访问。
  final pipeline = DataPipeline(
      multiManager: sl<MultiCommManager>(),
      protocolParser: sl<ProtocolParser>(),
      processor: sl<SimpleDataProcessor>(),
      configProvider: sl<DownloadConfigProvider>(),
      userConfigProvider: userConfigProvider);
  pipeline.start();
  sl.registerSingleton<DataPipeline>(pipeline); // 注册管道实例

  Log.d("DataPipeline created and started.", tag: "DI");

  Log.d("Service Locator: All services registered.", tag: "DI");

  // —— 这里初始化主题（根据持久化的 AppConfig）——
  final themeProvider = sl<ThemeProvider>(); // 触发实例化
  // 假设已在 AppConfig.init() 里加载
  final savedThemeIndex = userConfigProvider.getThemeIndex();
  themeProvider.setTheme(savedThemeIndex);
  Log.d("Theme initialized. index=${themeProvider.themeIndex}", tag: "DI");

  if (userProvider.isLoggedIn) {
    final syncService = DataSyncService();
    await syncService.initialize(
        userName: userProvider.username, userProvider: userProvider);
    //registerSyncService(userProvider.username);
    //sl<SyncService>().syncAll();
    //debugPrint(
    //   "[main] App startup: Logged in user found, starting initial sync.");
  }
}
