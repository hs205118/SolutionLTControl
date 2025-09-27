import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'download_base_pack.dart';
import 'download_base_provider.dart';
import 'language_pack.dart';
import '../core/utils/log.dart';
import 'dart:ui' as ui;

// 语言包提供者
class LanguageProvider extends DownloadBaseProvider<LanguagePack> {
  // 当前选中的语言包代码
  String _currentLanguage = 'zh_CN';

  // 当前语言包的翻译数据
  Map<String, String> _currentLanguageData = {};

  // SharedPreferences 键名
  static const String _preferenceKey = 'selected_language';

  String get currentLanguage => _currentLanguage;
  Map<String, String> get currentLanguageData => _currentLanguageData;

  @override
  LanguagePack? createPackage(dynamic data) {
    Log.i('LanguageProvider.createPackage: 开始创建语言包，数据类型: ${data.runtimeType}');

    try {
      if (data == null) {
        Log.w('LanguageProvider.createPackage: 传入数据为null');
        return null;
      }

      // 从JSON数据中提取必要信息
      final String code =
          data['Code'] as String? ?? data['Name'] as String? ?? '';
      final String name = data['Name'] as String? ?? '';
      final String version = data['Version'] as String? ?? '1.0.0';
      final String uId = data['UId'] as String? ?? data['Id'] as String? ?? '';
      final String verifyTag = data['VerifyTag'] as String? ?? '';

      if (code.isEmpty) {
        Log.w('LanguageProvider.createPackage: 语言包代码为空');
        return null;
      }

      // 验证是否为语言包类型
      if (verifyTag.isNotEmpty && verifyTag != 'Language') {
        Log.w(
          'LanguageProvider.createPackage: 文件类型不匹配，期望: Language，实际: $verifyTag',
        );
        return null;
      }

      final languagePack = LanguagePack(
        code: code,
        name: name.isEmpty ? code : name,
        version: version,
        uId: uId,
      );

      Log.i(
        'LanguageProvider.createPackage: 成功创建语言包 - 代码: $code, 名称: $name, 版本: $version',
      );
      return languagePack;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.createPackage: 创建语言包失败',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  @override
  LanguagePack createPackageFromJson(Map<String, dynamic> json) {
    Log.i('LanguageProvider.createPackageFromJson: 从JSON创建语言包');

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

  @override
  Future<void> initialize() async {
    Log.i('LanguageProvider.initialize: 开始初始化语言提供者');

    try {
      // 先调用父类初始化
      await super.initialize();

      // 再执行语言特定的初始化
      await _determineCurrentLanguage();
      await _loadCurrentLanguageData();

      Log.i('LanguageProvider.initialize: 语言提供者初始化完成，当前语言: $_currentLanguage');
    } catch (e, st) {
      Log.e('LanguageProvider.initialize: 初始化失败', error: e, stackTrace: st);
      // 即使初始化失败，也要确保有一个默认的语言设置
      _currentLanguage = 'zh_CN';
      _currentLanguageData = {};
    }
  }

  @override
  Future<void> _determineCurrentPackage() async {
    // 语言包的当前包确定逻辑在 _determineCurrentLanguage 中实现
    await _determineCurrentLanguage();
  }

  @override
  Future<void> _loadCurrentPackageData() async {
    // 语言包的数据加载逻辑在 _loadCurrentLanguageData 中实现
    await _loadCurrentLanguageData();
  }

  // 确定当前使用的语言
  Future<void> _determineCurrentLanguage() async {
    Log.i('LanguageProvider._determineCurrentLanguage: 开始确定当前语言');

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? savedLanguage = prefs.getString(_preferenceKey);

      Log.i(
        'LanguageProvider._determineCurrentLanguage: 保存的语言设置: $savedLanguage',
      );

      if (savedLanguage != null && await _isLanguageAvailable(savedLanguage)) {
        _currentLanguage = savedLanguage;
        Log.i(
          'LanguageProvider._determineCurrentLanguage: 使用保存的语言: $_currentLanguage',
        );
      } else {
        _currentLanguage = _getDefaultLanguage();
        Log.i(
          'LanguageProvider._determineCurrentLanguage: 使用默认语言: $_currentLanguage',
        );
      }

      // 保存当前语言设置
      await prefs.setString(_preferenceKey, _currentLanguage);
    } catch (e, st) {
      Log.e(
        'LanguageProvider._determineCurrentLanguage: 确定当前语言失败',
        error: e,
        stackTrace: st,
      );
      _currentLanguage = 'zh_CN'; // 回退到默认语言
    }
  }

  // 检查语言是否可用
  Future<bool> _isLanguageAvailable(String languageCode) async {
    Log.i('LanguageProvider._isLanguageAvailable: 检查语言是否可用: $languageCode');

    try {
      // 检查是否在支持的语言包列表中
      final bool isSupported = supportedPackages.any(
        (pack) => pack.code == languageCode,
      );

      if (isSupported) {
        Log.i('LanguageProvider._isLanguageAvailable: 语言 $languageCode 在支持列表中');
        return true;
      }

      // 检查外部下载的语言包
      final directory = await getPackagesDirectory();
      final file = File('${directory.path}/$languageCode.json');
      final bool fileExists = await file.exists();

      Log.i(
        'LanguageProvider._isLanguageAvailable: 语言 $languageCode 外部文件存在: $fileExists',
      );

      if (fileExists) {
        return true;
      }

      // 检查内置的语言包
      try {
        await rootBundle.loadString('$assetsPath/$languageCode.json');
        Log.i('LanguageProvider._isLanguageAvailable: 语言 $languageCode 内置文件存在');
        return true;
      } catch (e) {
        Log.w(
          'LanguageProvider._isLanguageAvailable: 语言 $languageCode 内置文件不存在',
        );
      }

      return false;
    } catch (e, st) {
      Log.e(
        'LanguageProvider._isLanguageAvailable: 检查语言可用性失败',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  // 获取默认语言
  String _getDefaultLanguage() {
    Log.i('LanguageProvider._getDefaultLanguage: 获取默认语言');

    try {
      // 首先尝试使用系统语言
      final Locale systemLocale = ui.window.locale;
      final String systemLanguageCode =
          '${systemLocale.languageCode}_${systemLocale.countryCode ?? systemLocale.languageCode.toUpperCase()}';

      Log.i(
        'LanguageProvider._getDefaultLanguage: 系统语言代码: $systemLanguageCode',
      );

      // 检查系统语言是否在支持列表中
      if (supportedPackages.any((pack) => pack.code == systemLanguageCode)) {
        Log.i(
          'LanguageProvider._getDefaultLanguage: 使用系统语言: $systemLanguageCode',
        );
        return systemLanguageCode;
      }

      // 尝试只使用语言代码（不包含国家代码）
      final String languageOnly = systemLocale.languageCode;
      final LanguagePack? matchingPack = supportedPackages
          .where((pack) => pack.code.startsWith(languageOnly))
          .firstOrNull;

      if (matchingPack != null) {
        Log.i(
          'LanguageProvider._getDefaultLanguage: 使用匹配的语言: ${matchingPack.code}',
        );
        return matchingPack.code;
      }

      // 如果都没有找到，使用第一个可用的语言包
      if (supportedPackages.isNotEmpty) {
        final defaultCode = supportedPackages.first.code;
        Log.i('LanguageProvider._getDefaultLanguage: 使用第一个可用语言: $defaultCode');
        return defaultCode;
      }

      // 最后回退到中文
      Log.w('LanguageProvider._getDefaultLanguage: 没有找到任何语言包，回退到中文');
      return 'zh_CN';
    } catch (e, st) {
      Log.e(
        'LanguageProvider._getDefaultLanguage: 获取默认语言失败',
        error: e,
        stackTrace: st,
      );
      return 'zh_CN';
    }
  }

  // 加载当前语言数据
  Future<void> _loadCurrentLanguageData() async {
    Log.i(
      'LanguageProvider._loadCurrentLanguageData: 开始加载当前语言数据: $_currentLanguage',
    );

    try {
      String content;

      // 首先尝试加载外部下载的语言包
      final directory = await getPackagesDirectory();
      final externalFile = File('${directory.path}/$_currentLanguage.json');

      if (await externalFile.exists()) {
        content = await externalFile.readAsString();
        Log.i(
          'LanguageProvider._loadCurrentLanguageData: 使用外部语言包: $_currentLanguage',
        );
      } else {
        // 尝试加载内置语言包
        try {
          content = await rootBundle.loadString(
            '$assetsPath/$_currentLanguage.json',
          );
          Log.i(
            'LanguageProvider._loadCurrentLanguageData: 使用内置语言包: $_currentLanguage',
          );
        } catch (e) {
          Log.w(
            'LanguageProvider._loadCurrentLanguageData: 找不到语言包文件: $_currentLanguage',
          );
          throw Exception('找不到语言包文件: $_currentLanguage');
        }
      }

      final data = json.decode(content);

      // 验证文件类型
      final String? fileVerifyTag = data['VerifyTag'] as String?;
      if (fileVerifyTag != null && fileVerifyTag != 'Language') {
        Log.w(
          'LanguageProvider._loadCurrentLanguageData: 文件类型不匹配，期望: Language，实际: $fileVerifyTag',
        );
        throw Exception('文件类型不匹配: $fileVerifyTag');
      }

      // 提取翻译数据
      if (data['Translations'] != null) {
        _currentLanguageData = Map<String, String>.from(data['Translations']);
        Log.i(
          'LanguageProvider._loadCurrentLanguageData: 成功加载 ${_currentLanguageData.length} 个翻译条目',
        );
      } else if (data is Map<String, dynamic>) {
        // 向后兼容：如果没有 Translations 字段，尝试直接使用整个数据
        _currentLanguageData = {};
        data.forEach((key, value) {
          if (value is String &&
              !['Code', 'Name', 'Version', 'VerifyTag', 'UId'].contains(key)) {
            _currentLanguageData[key] = value;
          }
        });
        Log.i(
          'LanguageProvider._loadCurrentLanguageData: 兼容模式加载了 ${_currentLanguageData.length} 个翻译条目',
        );
      } else {
        Log.w('LanguageProvider._loadCurrentLanguageData: 语言包格式不正确');
        _currentLanguageData = {};
      }
    } catch (e, st) {
      Log.e(
        'LanguageProvider._loadCurrentLanguageData: 加载当前语言数据失败',
        error: e,
        stackTrace: st,
      );
      _currentLanguageData = {};
    }
  }

  // 翻译方法
  String translate(String key) {
    if (key.isEmpty) {
      Log.w('LanguageProvider.translate: 传入的翻译键为空');
      return key;
    }

    final String? translation = _currentLanguageData[key];

    if (translation == null) {
      Log.w('LanguageProvider.translate: 找不到翻译键: $key，当前语言: $_currentLanguage');
      return key; // 如果找不到翻译，返回原始键
    }

    return translation;
  }

  // 切换语言
  Future<bool> changeLanguage(String languageCode) async {
    Log.i('LanguageProvider.changeLanguage: 开始切换语言到: $languageCode');

    try {
      if (languageCode == _currentLanguage) {
        Log.i('LanguageProvider.changeLanguage: 语言没有变化，无需切换');
        return true;
      }

      // 检查语言是否可用
      if (!await _isLanguageAvailable(languageCode)) {
        Log.w('LanguageProvider.changeLanguage: 语言不可用: $languageCode');
        return false;
      }

      // 保存新的语言设置
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_preferenceKey, languageCode);

      // 更新当前语言
      _currentLanguage = languageCode;

      // 重新加载语言数据
      await _loadCurrentLanguageData();

      // 通知监听者
      notifyListeners();

      Log.i('LanguageProvider.changeLanguage: 成功切换到语言: $languageCode');
      return true;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.changeLanguage: 切换语言失败',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  // 获取所有可用的语言包（包括内置和下载的）
  List<LanguagePack> getAllAvailableLanguages() {
    Log.i('LanguageProvider.getAllAvailableLanguages: 获取所有可用语言包');

    try {
      final List<LanguagePack> allLanguages = List<LanguagePack>.from(
        supportedPackages,
      );

      Log.i(
        'LanguageProvider.getAllAvailableLanguages: 返回 ${allLanguages.length} 个语言包',
      );
      return allLanguages;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.getAllAvailableLanguages: 获取所有可用语言包失败',
        error: e,
        stackTrace: st,
      );
      return [];
    }
  }

  // 检查是否有语言包更新
  Future<void> checkForUpdates() async {
    Log.i('LanguageProvider.checkForUpdates: 开始检查语言包更新');

    try {
      await fetchAvailablePackages();
      Log.i('LanguageProvider.checkForUpdates: 语言包更新检查完成');
    } catch (e, st) {
      Log.e(
        'LanguageProvider.checkForUpdates: 检查更新失败',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<bool> downloadPackage(LanguagePack package) async {
    Log.i('LanguageProvider.downloadPackage: 开始下载语言包: ${package.code}');

    try {
      final bool result = await super.downloadPackage(package);

      if (result) {
        Log.i('LanguageProvider.downloadPackage: 语言包下载成功: ${package.code}');

        // 如果当前语言就是刚下载的包，重新加载语言数据
        if (_currentLanguage == package.code) {
          await _loadCurrentLanguageData();
          notifyListeners();
        }
      } else {
        Log.w('LanguageProvider.downloadPackage: 语言包下载失败: ${package.code}');
      }

      return result;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.downloadPackage: 下载语言包异常',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  // 获取语言包信息
  LanguagePack? getLanguagePackInfo(String languageCode) {
    Log.i('LanguageProvider.getLanguagePackInfo: 获取语言包信息: $languageCode');

    try {
      final LanguagePack? pack = supportedPackages
          .where((pack) => pack.code == languageCode)
          .firstOrNull;

      if (pack != null) {
        Log.i('LanguageProvider.getLanguagePackInfo: 找到语言包: ${pack.name}');
      } else {
        Log.w('LanguageProvider.getLanguagePackInfo: 未找到语言包: $languageCode');
      }

      return pack;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.getLanguagePackInfo: 获取语言包信息失败',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  // 删除下载的语言包
  Future<bool> deleteLanguagePack(String languageCode) async {
    Log.i('LanguageProvider.deleteLanguagePack: 开始删除语言包: $languageCode');

    try {
      // 不能删除当前正在使用的语言包
      if (languageCode == _currentLanguage) {
        Log.w(
          'LanguageProvider.deleteLanguagePack: 不能删除当前使用的语言包: $languageCode',
        );
        return false;
      }

      final bool result = await deletePackage(languageCode);

      if (result) {
        Log.i('LanguageProvider.deleteLanguagePack: 成功删除语言包: $languageCode');
      } else {
        Log.w('LanguageProvider.deleteLanguagePack: 删除语言包失败: $languageCode');
      }

      return result;
    } catch (e, st) {
      Log.e(
        'LanguageProvider.deleteLanguagePack: 删除语言包异常',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  // 刷新语言包列表
  Future<void> refreshLanguagePackages() async {
    Log.i('LanguageProvider.refreshLanguagePackages: 开始刷新语言包列表');

    try {
      await loadSupportedPackages();
      notifyListeners();

      Log.i('LanguageProvider.refreshLanguagePackages: 语言包列表刷新完成');
    } catch (e, st) {
      Log.e(
        'LanguageProvider.refreshLanguagePackages: 刷新语言包列表失败',
        error: e,
        stackTrace: st,
      );
    }
  }

  // 获取翻译统计信息
  Map<String, dynamic> getTranslationStats() {
    Log.i('LanguageProvider.getTranslationStats: 获取翻译统计信息');

    try {
      return {
        'currentLanguage': _currentLanguage,
        'translationCount': _currentLanguageData.length,
        'supportedLanguagesCount': supportedPackages.length,
        //'availableUpdatesCount': availablePackages.length,
      };
    } catch (e, st) {
      Log.e(
        'LanguageProvider.getTranslationStats: 获取翻译统计信息失败',
        error: e,
        stackTrace: st,
      );
      return {};
    }
  }
}
