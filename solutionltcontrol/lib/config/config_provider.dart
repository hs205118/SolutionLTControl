import 'package:solutionltcontrol/data/repositories/settings_config.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../core/utils/log.dart';
import 'app_config.dart';
import 'download_base_provider.dart';
import 'download_base_pack.dart';

import 'dart:ui' as ui;
import 'dart:convert';
import 'package:rxdart/rxdart.dart';
import 'dart:io';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

// 配置包提供者
class ConfigProvider extends DownloadBaseProvider<ConfigPack> {
  @override
  ConfigPack createPackage(data) {
    return new ConfigPack(
      code: data['Code'],
      name: data['Name'],
      version: data['Version'],
      uId: '',
    );
  }

  @override
  String get verifyTag => 'LTConfig';

  @override
  String get assetsPath => 'assets/config';

  @override
  String get apiEndpointGetPacket => '/api/languages/getLanguaes';

  @override
  String get apiEndpointDownloadPacket => '/api/languages/download';

  @override
  String get currentLanguageCode {
    //如果还没有设置语言则根据操作系统去获取语言
    if (AppConfig.instance.language == "") {
      //获取默认语言，根据操作系统，暂时临时处理成zh_CN
      AppConfig.instance.setLanguage('zh_CN');
    }

    return AppConfig.instance.language;
  }

  @override
  bool setCurrentLanguageCode(String curLanguageCode) {
    AppConfig.instance.setLanguage(curLanguageCode);
    return true;
  }

  late SettingsConfig currentSettingsConfigData;

  @override
  Future<void> loadCurrentPackageData() async {
    try {
      String strPath = await getConfigPath();
      final jsonStr = await rootBundle.loadString(strPath);
      final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
      currentSettingsConfigData = SettingsConfig.fromJson(jsonMap);
    } catch (e) {}
  }

  @override
  ConfigPack createPackageFromJson(Map<String, dynamic> json) {
    try {
      final languagePack = ConfigPack.fromJson(json);
      Log.i(
        'LanguageProvider.createPackageFromJson: 成功创建语言包 - ${languagePack.code}',
      );
      return languagePack;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.createPackageFromJson: 从JSON创建语言包失败',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }
}
