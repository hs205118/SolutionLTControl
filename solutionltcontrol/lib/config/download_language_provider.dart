import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:solutionltcontrol/config/user_config_provider.dart';
import '../core/utils/log.dart';
import 'download_base_provider.dart';
import 'download_base_pack.dart';
import 'dart:convert';
import 'package:flutter/services.dart';

// 配置包提供者
class DownloadLanguageProvider extends DownloadBaseProvider<LanguagePack> {
  DownloadLanguageProvider({super.userProvider});

  @override
  LanguagePack createPackage(data) {
    return LanguagePack(
      code: data['Code'],
      name: data['Name'],
      version: data['Version'],
      uId: '',
    );
  }

  @override
  String get verifyTag => 'Language';

  @override
  String get assetsPath => 'assets/languages';

  @override
  String get apiEndpointGetPacket => '/api/languages/getLanguages';

  @override
  String get apiEndpointDownloadPacket => '/api/languages/download';

  @override
  String getLanguageCode(UserConfigProvider userConfigProvider) {
    String languageCode = userConfigProvider.getLanguageCode();
    debugPrint('当前语言代码: $languageCode');
    return languageCode;
  }

  @override
  Future<bool> setCurrentLanguageCode(
    String curLanguageCode,
    UserConfigProvider userConfigProvider,
  ) async {
    await userConfigProvider.setLanguageCode(curLanguageCode);
    return true;
  }

  // 当前语言包的翻译数据
  Map<String, String> currentLanguageData = {};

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
        final file = File(strPath);
        if (!await file.exists()) {
          Log.w('文件不存在: $strPath');
          return false;
        }
        //从外部文件读取
        jsonStr = await file.readAsString();
      }
      final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
      jsonMap.forEach((key, value) {
        if (value is String &&
            !['Code', 'Name', 'Version', 'VerifyTag', 'UId'].contains(key)) {
          currentLanguageData[key] = value;
        }
      });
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
  LanguagePack createPackageFromJson(Map<String, dynamic> json) {
    try {
      final languagePack = LanguagePack.fromJson(json);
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

  // 翻译方法
  String translate(
    String key, [
    Map<String, Object?> parameters = const {},
  ]) {
    if (key.isEmpty) {
      Log.w('LanguageProvider.translate: 传入的翻译键为空');
      return key;
    }

    final String? translation = currentLanguageData[key];

    if (translation == null) {
      return key; // 如果找不到翻译，返回原始键
    }

    var result = translation;
    parameters.forEach((name, value) {
      result = result.replaceAll('{$name}', value?.toString() ?? '');
    });
    return result;
  }
}
