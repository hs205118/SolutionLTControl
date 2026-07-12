import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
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

Future<void> configureDependencies() async {
  try {
    // -------------------
    // 1. 核心初始化任务 (按顺序执行)
    // -------------------
    await Log.init();
    Log.d("Service Locator: Initialization started.", tag: "DI");

    // 仅在桌面平台使用 ffi 实现并设置为默认 factory
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      try {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi; // 全局生效，务必在第一次 DB 访问前设置
      } catch (e, stack) {
        Log.e("Failed to initialize sqflite ffi", error: e, stackTrace: stack);
        // 如果数据库初始化失败，后续可能都会失败，是否继续？
        // 选择继续尝试，或者直接抛出
        rethrow;
      }
    }

    try {
      await AppConfig.instance.init();
      sl.registerSingleton<AppConfig>(AppConfig.instance);
      Log.d("AppConfig initialized and registered.", tag: "DI");
    } catch (e, stack) {
      Log.e("Failed to initialize AppConfig", error: e, stackTrace: stack);
      rethrow;
    }

    // -------------------
    // 1.5 预初始化数据库（确保在任何数据库操作之前）
    // -------------------
    try {
      final appDatabase = AppDatabase();
      // 预先触发数据库初始化，确保表已创建
      final db = await appDatabase.database;
      Log.i('[DI] 数据库预初始化成功，路径: ${db.path}');
      // 注册为单例，确保所有地方使用同一个实例
      sl.registerSingleton<AppDatabase>(appDatabase);
    } catch (e, stack) {
      Log.e('[DI] 数据库预初始化失败', error: e, stackTrace: stack);
      rethrow;
    }

    final runningSectionProvider = RunningSectionProvider();
    sl.registerSingleton<RunningSectionProvider>(runningSectionProvider);

    // -------------------
    // 2. 注册服务和 Provider (从底层到上层)
    // -------------------
    // 修改时间：2026-07-11  修改原因：将已预初始化的本地数据库清理能力注入
    // UserProvider，保证手机端退出登录时只清理当前 userCode 所属缓存。
    final userProvider = UserProvider(
      purgeUserData: sl<AppDatabase>().purgeUserData,
    );
    final configStorageProvider = ConfigStorageProvider();
    final userConfigProvider = UserConfigProvider();
    final multiCommManager = MultiCommManager([]);
    final databaseDataStorage = DatabaseDataStorage();
    final themeProvider = ThemeProvider();

    // 注册监听者（在初始化之前注册，确保用户变更时能通知到）
    userProvider.registerWatcher(configStorageProvider);
    userProvider.registerWatcher(userConfigProvider);

    // 先初始化 userProvider 和 userConfigProvider，确保语言配置已加载
    try {
      await userProvider.tryAutoLogin();
      if (userProvider.isLoggedIn &&
          (userProvider.userCode?.trim().isNotEmpty ?? false)) {
        await sl<AppDatabase>().transferAnonymousDataToUser(
          userProvider.userCode!.trim(),
        );
      }
      await configStorageProvider.initialize();
      await userConfigProvider.initialize();
    } catch (e, stack) {
      Log.e("Failed to initialize User/Config providers",
          error: e, stackTrace: stack);
      rethrow;
    }

    // 初始化语言提供者 (需要在 SyncService 之前，且需要 userConfigProvider 已初始化)
    final languageProvider =
        DownloadLanguageProvider(userProvider: userProvider);
    try {
      await languageProvider.initialize(userConfigProvider);
      await languageProvider.changePackage(
        userConfigProvider.getLanguageCode(),
        userConfigProvider,
        false,
      );
    } catch (e, stack) {
      Log.e("Failed to initialize LanguageProvider",
          error: e, stackTrace: stack);
    }
    sl.registerSingleton<DownloadLanguageProvider>(languageProvider);

    // 创建 SyncService (需要 languageProvider)
    final syncService =
        SyncService(userProvider, languageProvider, userConfigProvider);

    //注册数据同步的服务
    sl.registerSingleton<SyncService>(syncService);

    // 注册 syncService 为监听者
    userProvider.registerWatcher(syncService);

    sl.registerSingleton<UserConfigProvider>(userConfigProvider);
    // 配置存储 Provider (有异步初始化，所以先创建再注册)
    sl.registerSingleton<ConfigStorageProvider>(configStorageProvider);
    sl.registerSingleton<UserProvider>(userProvider);

    /*
//20260526: 999999999999999
//暂时先屏蔽这个功能发布版本后再启用
    sl.registerLazySingleton<DeviceRegistryApi>(
      () => DeviceRegistryApi(userProvider),
    );

    
    
    
    sl.registerLazySingleton<DeviceRegistryCacheService>(
      () => DeviceRegistryCacheService(sl<DeviceRegistryApi>()),
    );
    */

    // 外部依赖 & 核心服务
    sl.registerLazySingleton<MultiCommManager>(() => multiCommManager);
    sl.registerLazySingleton<DatabaseDataStorage>(() => databaseDataStorage);
    sl.registerLazySingleton<ProtocolParser>(() => SimpleProtocolParser());

    // 数据处理器 (依赖于其他服务)
    final simpleDataProcessor = SimpleDataProcessor(
        storage: databaseDataStorage,
        configStorageProvider: configStorageProvider,
        userProvider: userProvider,
        runningSectionProvider: runningSectionProvider,
        multiCommManager: multiCommManager,
        userConfigProvider: userConfigProvider);
    sl.registerLazySingleton<SimpleDataProcessor>(
      () => simpleDataProcessor,
    );

    // languageProvider 已在上面初始化并注册

    final configProvider = DownloadConfigProvider(userProvider: userProvider);
    try {
      if (!await configProvider.initialize(userConfigProvider)) {
        throw Exception("DownloadConfigProvider initialize returned false");
      }
      //设置当前程序语言
      await configProvider.changePackage(
        userConfigProvider.getConfigLanguageCode(),
        userConfigProvider,
        false,
      );
    } catch (e, stack) {
      Log.e("Failed to initialize DownloadConfigProvider",
          error: e, stackTrace: stack);
      rethrow;
    }
    sl.registerSingleton<DownloadConfigProvider>(configProvider);

    // 无需异步初始化的 Provider
    sl.registerLazySingleton<ThemeProvider>(() => themeProvider);

    // -------------------
    // 3. 注册并启动数据管道 (DataPipeline)
    // -------------------
    // 由于 DataPipeline 需要在启动时就开始工作，我们在这里直接创建它
    // 并调用 start() 方法。我们也可以将它注册，以便在需要时访问。
    try {
      final pipeline = DataPipeline(
          multiManager: multiCommManager,
          protocolParser: sl<ProtocolParser>(),
          processor: simpleDataProcessor,
          configProvider: configProvider);
      pipeline.start();
      sl.registerSingleton<DataPipeline>(pipeline); // 注册管道实例
      Log.d("DataPipeline created and started.", tag: "DI");
    } catch (e, stack) {
      Log.e("Failed to start DataPipeline", error: e, stackTrace: stack);
    }

    Log.d("Service Locator: All services registered.", tag: "DI");

    // —— 这里初始化主题（根据持久化的 AppConfig）——
    // 假设已在 AppConfig.init() 里加载
    final savedThemeIndex = userConfigProvider.getThemeIndex();
    themeProvider.setTheme(savedThemeIndex);
    Log.d("Theme initialized. index=${themeProvider.themeIndex}", tag: "DI");

    //注册数据同步
  } catch (e, stack) {
    Log.e("Fatal error in configureDependencies", error: e, stackTrace: stack);
    // 这里可以选择 rethrow，让 main.dart 捕获并显示错误页
    rethrow;
  }
}
