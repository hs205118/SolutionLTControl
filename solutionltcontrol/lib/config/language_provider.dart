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
class LanguageProvider extends DownloadBaseProvider<LanguagePack> {
  @override
  LanguagePack createPackage(data) {
    return new LanguagePack(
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
  String get currentLanguageCode {
    return AppConfig.instance.language;
  }

  @override
  bool setCurrentLanguageCode(String curLanguageCode) {
    AppConfig.instance.setLanguage(curLanguageCode);
    return true;
  }

  // 当前语言包的翻译数据
  Map<String, String> currentLanguageData = {};

  @override
  Future<void> loadCurrentPackageData() async {
    try {
      String strPath = await getConfigPath();
      final jsonStr = await rootBundle.loadString(strPath);
      final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
      jsonMap.forEach((key, value) {
        if (value is String &&
            !['Code', 'Name', 'Version', 'VerifyTag', 'UId'].contains(key)) {
          currentLanguageData[key] = value;
        }
      });
    } catch (e) {}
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
  String translate(String key) {
    if (key.isEmpty) {
      Log.w('LanguageProvider.translate: 传入的翻译键为空');
      return key;
    }

    final String? translation = currentLanguageData[key];

    if (translation == null) {
      return key; // 如果找不到翻译，返回原始键
    }

    return translation;
  }
}
