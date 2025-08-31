import 'dart:convert';
import 'package:rxdart/rxdart.dart';
import 'dart:io';
import 'settings_config.dart';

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
    final file = File(filePath);
    if (await file.exists()) {
      final content = await file.readAsString();
      //print("Loaded content: jsondevoce");
      final json = jsonDecode(content);
      print("Loaded content: xxxx");
      final config = SettingsConfig.fromJson(json);
      _configSubject.add(config);
      print("Loaded config: $config");
      return config;
    } else {
      final config = SettingsConfig(deviceList: []);
      _configSubject.add(config);
      return config;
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
