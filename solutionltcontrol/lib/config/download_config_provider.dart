import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/data/repositories/settings_config.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../core/utils/log.dart';
import 'download_base_provider.dart';
import 'download_base_pack.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

// 配置包提供者
class DownloadConfigProvider extends DownloadBaseProvider<ConfigPack> {
  @override
  ConfigPack createPackage(data) {
    return ConfigPack(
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
  String getLanguageCode(UserConfigProvider userConfigProvider) {
    return userConfigProvider.getConfigLanguageCode();
  }

  @override
  Future<bool> setCurrentLanguageCode(
    String curLanguageCode,
    UserConfigProvider userConfigProvider,
  ) async {
    await userConfigProvider.setConfigLanguageCode(curLanguageCode);
    return true;
  }

  late SettingsConfig currentSettingsConfigData;

  ///获取设备名字

  String getDeviceName(int? mtCode, String? strNameDefault) {
    try {
      if (mtCode == null) {
        return strNameDefault ?? '';
      }
      var device = currentSettingsConfigData.deviceList
          .firstWhere((element) => element.deviceCode == mtCode);
      if (device.deviceName.isEmpty) {
        return strNameDefault ?? '';
      }
      return device.deviceName;
    } catch (e) {
      return strNameDefault ?? '';
    }
  }

  String getUniteName(int? mtCode, int? uniteCode, String? strNameDefault) {
    try {
      if (mtCode == null || uniteCode == null) {
        return strNameDefault ?? '';
      }
      var device = currentSettingsConfigData.deviceList
          .firstWhere((element) => element.deviceCode == mtCode);
      if (device.listUnit.isEmpty) {
        return strNameDefault ?? '';
      }
      var vUnite = device.listUnit
          .firstWhere((element) => element.unitCode == uniteCode);
      if (vUnite.unitName.isEmpty) {
        return strNameDefault ?? '';
      }
      return vUnite.unitName;
    } catch (e) {
      return strNameDefault ?? '';
    }
  }

  String getMaterialName(int? mtCode, int? uniteCode, String? strNameDefault) {
    try {
      if (mtCode == null || uniteCode == null) {
        return strNameDefault ?? '';
      }
      var device = currentSettingsConfigData.deviceList
          .firstWhere((element) => element.deviceCode == mtCode);
      if (device.listUnit.isEmpty) {
        return strNameDefault ?? '';
      }
      var vUnite = device.listUnit
          .firstWhere((element) => element.unitCode == uniteCode);
      if (vUnite.material.isEmpty) {
        return strNameDefault ?? '';
      }
      return vUnite.material;
    } catch (e) {
      return strNameDefault ?? '';
    }
  }

  @override
  Future<bool> loadCurrentPackageData(
    UserConfigProvider userConfigProvider,
  ) async {
    try {
      var vConfig = await getConfig(userConfigProvider);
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
      return true;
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
