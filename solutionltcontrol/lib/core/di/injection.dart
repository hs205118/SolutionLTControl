import 'package:get_it/get_it.dart';
//import '../../services/communication/communication_manager.dart';
//import '../../services/data/data_processor.dart';
//import '../../data/datasources/local/data_local_datasource.dart';
//import '../../data/repositories/data_repository_impl.dart';
//import '../../domain/repositories/data_repository.dart';

final GetIt getIt = GetIt.instance;

Future<void> configureDependencies() async {
  /*
  // 服务层
  getIt.registerLazySingleton<CommunicationManager>(
    () => CommunicationManager(),
  );

  getIt.registerLazySingleton<DataProcessor>(() => DataProcessor());

  // 数据源层
  getIt.registerLazySingleton<DataLocalDataSource>(
    () => DataLocalDataSourceImpl(),
  );

  // 仓库层
  getIt.registerLazySingleton<DataRepository>(
    () => DataRepositoryImpl(localDataSource: getIt<DataLocalDataSource>()),
  );
  */
}
