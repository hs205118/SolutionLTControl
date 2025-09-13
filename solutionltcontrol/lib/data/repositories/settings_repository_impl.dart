import 'dart:convert';
import 'package:rxdart/rxdart.dart';
import 'dart:io';
import 'settings_config.dart';
import 'package:flutter/services.dart' show rootBundle;

abstract class SettingsRepository {
  Future<SettingsConfig> loadConfig();
  Future<void> saveConfig(SettingsConfig config);
  Stream<SettingsConfig> watchConfig(); // 🔑 支持监听变化
}

class SettingsRepositoryImpl implements SettingsRepository {
  final String filePath;
  final _configSubject = BehaviorSubject<SettingsConfig>();

  SettingsRepositoryImpl(this.filePath);

  @override
  Future<SettingsConfig> loadConfig() async {
    try {
      final jsonStr = await rootBundle.loadString('assets/config/config.json');
      final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
      return SettingsConfig.fromJson(jsonMap);
    } catch (e) {
      print('加载配置文件失败: $e');
      return SettingsConfig(
        urlServer: 'http://localhost:37297/api',
        deviceList: [],
      ); // 返回空配置，防止崩溃
    }
  }

  @override
  Future<void> saveConfig(SettingsConfig config) async {
    final file = File(filePath);
    await file.writeAsString(jsonEncode(config.toJson()));
    _configSubject.add(config);
  }

  @override
  Stream<SettingsConfig> watchConfig() => _configSubject.stream;
}
