import 'dart:math';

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
  String get apiEndpointGetPacket => '/api/settingConfig/getConfigs';

  @override
  String get apiEndpointDownloadPacket => '/api/settingConfig/download';

  @override
  String get currentLanguageCode {
    return AppConfig.instance.configLanguageCode;
  }

  @override
  bool setCurrentLanguageCode(String curLanguageCode) {
    AppConfig.instance.setConfigLanguageCode(curLanguageCode);
    return true;
  }

  late SettingsConfig currentSettingsConfigData;

  @override
  Future<bool> loadCurrentPackageData() async {
    try {
      var vConfig = await getConfig();
      if (vConfig == null) {
        Log.w('配置不存在');
        return false;
      }
      String strPath = vConfig.filePath;

      String jsonStr = "";
      if (vConfig.isInternFile) {
        //从打包的Assert目录下读取
        try {
          jsonStr = await rootBundle.loadString(strPath);
        } catch (e) {
          Log.e('Assets 文件不存在: $strPath', error: e);
          return false; // 或者抛出异常
        }
      } else {
        //从外部文件读取
        final file = File(strPath);
        if (!await file.exists()) {
          Log.w('文件不存在: $strPath');
          return false;
        }
        jsonStr = await file.readAsString();
      }
      final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
      currentSettingsConfigData = SettingsConfig.fromJson(jsonMap);
      return false;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.createPackageFromJson: 从JSON创建语言包失败',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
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
