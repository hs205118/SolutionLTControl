import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/app.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/core/di/injection.dart' as di;
import 'package:solutionltcontrol/error_app.dart';
import 'core/utils/log.dart';
import 'presentation/home_page.dart';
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
    // 一行代码完成所有服务的初始化和注册
    await di.configureDependencies();

    // 运行应用
    runApp(const MyApp());
  } catch (e) {
    runApp(ErrorApp(error: e.toString()));
  }
}
