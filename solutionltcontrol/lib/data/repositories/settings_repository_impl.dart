import 'dart:convert';
import 'package:rxdart/rxdart.dart';
import 'dart:io';
import 'settings_config.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

class SettingsRepositoryImpl extends ChangeNotifier {
  final String filePath;
  late SettingsConfig _config;

  SettingsRepositoryImpl(this.filePath);

  @override
  SettingsConfig get currentConfig => _config;

  @override
  Future<SettingsConfig> loadConfig() async {
    try {
      final jsonStr = await rootBundle.loadString('assets/config/config.json');
      final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
      _config = SettingsConfig.fromJson(jsonMap);
    } catch (e) {
      print('加载配置文件失败: $e');
      _config = SettingsConfig(
        urlServer: 'http://localhost:37297/api',
        deviceList: [],
      );
    }
    notifyListeners(); // 🔔 通知外部
    return _config;
  }

  @override
  Future<void> saveConfig(SettingsConfig config) async {
    final file = File(filePath);
    await file.writeAsString(jsonEncode(config.toJson()));
    _config = config;
    notifyListeners(); // 🔔 通知外部
  }
}
