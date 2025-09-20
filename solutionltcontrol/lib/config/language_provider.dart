import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/config/app_config.dart';
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'language_pack.dart';

class LanguageProvider extends ChangeNotifier {
  String _currentLanguage = 'zh_CN';
  Map<String, String> _currentLanguageData = {};
  List<LanguagePack> _availableLanguages = [];
  List<LanguagePack> _downloadedLanguages = [];

  // 语言包文件路径
  static const String ASSETS_LANGUAGE_PATH = 'assets/languages';
  static const String DOWNLOADED_LANGUAGE_PATH = 'languages';
  static const String LANGUAGE_INFO_FILE = 'language_info.json';

  String get currentLanguage => _currentLanguage;
  Map<String, String> get currentLanguageData => _currentLanguageData;
  List<LanguagePack> get availableLanguages => _availableLanguages;
  List<LanguagePack> get downloadedLanguages => _downloadedLanguages;

  // 默认支持的语言（这些语言包放在assets中）
  static const Map<String, String> DEFAULT_LANGUAGES = {
    'zh_CN': '1.0.0',
    'en_US': '1.0.0',
  };

  LanguageProvider();

  // 初始化语言设置
  Future<void> initialize() async {
    await _loadDownloadedLanguages();
    await _determineCurrentLanguage();
    await _loadCurrentLanguageData();
  }

  // 获取当前语言的本地化标识
  String getCurrentLocale() {
    if (_currentLanguage.contains('_')) {
      return _currentLanguage.split('_')[0];
    }
    return _currentLanguage;
  }

  // 确定当前应该使用的语言
  Future<void> _determineCurrentLanguage() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? savedLanguage = prefs.getString('current_language');

    if (savedLanguage != null && await _isLanguageAvailable(savedLanguage)) {
      _currentLanguage = savedLanguage;
    } else {
      String systemLanguage = _getSystemLanguage();
      if (await _isLanguageAvailable(systemLanguage)) {
        _currentLanguage = systemLanguage;
      } else {
        _currentLanguage = 'zh_CN';
      }
    }

    await prefs.setString('current_language', _currentLanguage);
  }

  // 获取系统语言
  String _getSystemLanguage() {
    Locale systemLocale = ui.window.locale;
    String languageCode = systemLocale.languageCode;
    String? countryCode = systemLocale.countryCode;

    if (languageCode == 'zh') {
      if (countryCode == 'CN' || countryCode == 'SG') {
        return 'zh_CN';
      } else if (countryCode == 'TW' || countryCode == 'HK') {
        return 'zh_TW';
      }
      return 'zh_CN';
    } else if (languageCode == 'en') {
      return 'en_US';
    } else if (languageCode == 'ja') {
      return 'ja_JP';
    } else if (languageCode == 'ko') {
      return 'ko_KR';
    }

    return 'zh_CN';
  }

  // 检查语言是否可用
  Future<bool> _isLanguageAvailable(String languageCode) async {
    if (DEFAULT_LANGUAGES.containsKey(languageCode)) {
      return true;
    }
    return _downloadedLanguages.any((pack) => pack.code == languageCode);
  }

  // 保存语言包信息到本地
  Future<void> _saveLanguageInfo(String languageCode, String version) async {
    try {
      final directory = await getLanguagesDirectory();
      final file = File(
        '${directory.path}/$DOWNLOADED_LANGUAGE_PATH/$LANGUAGE_INFO_FILE',
      );

      Map<String, dynamic> info = {};
      if (await file.exists()) {
        final content = await file.readAsString();
        info = json.decode(content);
      }

      info[languageCode] = version;

      // 确保目录存在
      final dir = Directory('${directory.path}/$DOWNLOADED_LANGUAGE_PATH');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      await file.writeAsString(json.encode(info));
    } catch (e) {
      print('保存语言包信息失败: $e');
    }
  }

  Future<Directory> getLanguagesDirectory() async {
    final String path = ASSETS_LANGUAGE_PATH;
    return Directory(path);
  }

  // 读取语言包信息
  Future<Map<String, String>> _loadLanguageInfo() async {
    try {
      final directory = await getLanguagesDirectory();
      final file = File(
        '${directory.path}/$DOWNLOADED_LANGUAGE_PATH/$LANGUAGE_INFO_FILE',
      );

      if (await file.exists()) {
        final content = await file.readAsString();
        final data = json.decode(content);
        return Map<String, String>.from(data);
      }
    } catch (e) {
      print('读取语言包信息失败: $e');
    }
    return {};
  }

  // 加载已下载的语言包列表
  Future<void> _loadDownloadedLanguages() async {
    _downloadedLanguages.clear();
    final languageInfo = await _loadLanguageInfo();

    // 添加默认语言
    DEFAULT_LANGUAGES.forEach((langCode, version) {
      _downloadedLanguages.add(
        LanguagePack(
          code: langCode,
          name: _getLanguageName(langCode),
          version: version,
          uId: '',
          isDefault: true,
          isDownloaded: true,
          localVersion: version,
        ),
      );
    });

    try {
      final directory = await getLanguagesDirectory();
      final languagesDir = Directory(
        '${directory.path}/$DOWNLOADED_LANGUAGE_PATH',
      );

      if (await languagesDir.exists()) {
        await for (FileSystemEntity entity in languagesDir.list()) {
          if (entity is File &&
              entity.path.endsWith('.json') &&
              !entity.path.endsWith(LANGUAGE_INFO_FILE)) {
            String fileName = entity.path.split('/').last;
            String langCode = fileName.replaceAll('.json', '');

            if (!DEFAULT_LANGUAGES.containsKey(langCode)) {
              String langName =
                  await _getLanguageNameFromFile(entity.path) ?? langCode;
              String localVersion = languageInfo[langCode] ?? '1.0.0';

              _downloadedLanguages.add(
                LanguagePack(
                  code: langCode,
                  name: langName,
                  version: localVersion,
                  uId: '',
                  isDefault: false,
                  isDownloaded: true,
                  localVersion: localVersion,
                ),
              );
            }
          }
        }
      }
    } catch (e) {
      print('加载已下载语言包失败: $e');
    }
  }

  // 从语言包文件中获取语言名称
  Future<String?> _getLanguageNameFromFile(String filePath) async {
    try {
      final file = File(filePath);
      final content = await file.readAsString();
      final data = json.decode(content);
      return data['language_name'] as String?;
    } catch (e) {
      return null;
    }
  }

  // 获取语言名称
  String _getLanguageName(String languageCode) {
    switch (languageCode) {
      case 'zh_CN':
        return '简体中文';
      case 'zh_TW':
        return '繁體中文';
      case 'en_US':
        return 'English';
      case 'ja_JP':
        return '日本語';
      case 'ko_KR':
        return '한국어';
      case 'fr_FR':
        return 'Français';
      case 'de_DE':
        return 'Deutsch';
      case 'es_ES':
        return 'Español';
      default:
        return languageCode;
    }
  }

  // 加载当前语言数据
  Future<void> _loadCurrentLanguageData() async {
    try {
      String content;

      if (DEFAULT_LANGUAGES.containsKey(_currentLanguage)) {
        content = await rootBundle.loadString(
          '$ASSETS_LANGUAGE_PATH/$_currentLanguage.json',
        );
      } else {
        final directory = await getLanguagesDirectory();
        final file = File(
          '${directory.path}/$DOWNLOADED_LANGUAGE_PATH/$_currentLanguage.json',
        );
        content = await file.readAsString();
      }

      final data = json.decode(content);
      _currentLanguageData = Map<String, String>.from(data);
    } catch (e) {
      print('加载语言包失败: $e');
      if (_currentLanguage != 'zh_CN') {
        _currentLanguage = 'zh_CN';
        await _loadCurrentLanguageData();
      }
    }
  }

  // 翻译文本
  String translate(String key) {
    return _currentLanguageData[key] ?? key;
  }

  // 切换语言
  Future<void> changeLanguage(String languageCode) async {
    if (_currentLanguage == languageCode) return;

    _currentLanguage = languageCode;
    await _loadCurrentLanguageData();

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_language', languageCode);

    notifyListeners();
  }

  // 从服务器获取可用语言包
  Future<void> fetchAvailableLanguages() async {
    try {
      final response = await http
          .get(
            Uri.parse(AppConfig.instance.urlServer + '/languages/getLanguaes'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        final jsonMap = json.decode(response.body);
        if (jsonMap['success'] == true) {
          List<dynamic> list = jsonMap['data'];

          List<LanguagePack> serverLanguages = list
              .map((lang) => LanguagePack.fromJson(lang))
              .toList();

          _availableLanguages.clear();

          // 对比服务器语言包和本地语言包
          for (LanguagePack serverPack in serverLanguages) {
            LanguagePack? localPack = _downloadedLanguages
                .where((pack) => pack.code == serverPack.code)
                .firstOrNull;

            if (localPack == null) {
              // 本地没有这个语言包，添加到可下载列表
              _availableLanguages.add(serverPack);
            } else if (!serverPack.isDefault &&
                localPack.localVersion != null) {
              // 本地有但不是默认语言包，检查版本
              if (LanguagePack.compareVersions(
                    serverPack.version,
                    localPack.localVersion!,
                  ) >
                  0) {
                // 服务器版本更新，添加到可升级列表
                serverPack.isDownloaded = true;
                serverPack.localVersion = localPack.localVersion;
                _availableLanguages.add(serverPack);
              }
            }
          }

          notifyListeners();
        } else {
          throw Exception('服务器返回错误: ${jsonMap['message']}');
        }
      } else {
        throw Exception('服务器返回错误: ${response.statusCode}');
      }
    } catch (e) {
      print('获取语言包列表失败: $e');
      throw Exception('网络连接失败，请检查网络设置');
    }
  }

  // 下载语言包
  Future<bool> downloadLanguagePack(LanguagePack languagePack) async {
    try {
      print(
        "xxxx:" +
            AppConfig.instance.urlServer +
            '/languages/download/${languagePack.uId}',
      );
      final response = await http
          .get(
            Uri.parse(
              AppConfig.instance.urlServer +
                  '/languages/download/${languagePack.uId}',
            ),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(Duration(seconds: 60));

      if (response.statusCode == 200) {
        final directory = ASSETS_LANGUAGE_PATH;
        final languagesDir = Directory(directory);

        if (!await languagesDir.exists()) {
          await languagesDir.create(recursive: true);
        }

        final file = File('${languagesDir.path}/${languagePack.code}.json');
        await file.writeAsString(response.body);

        // 保存语言包版本信息
        await _saveLanguageInfo(languagePack.code, languagePack.version);

        // 更新本地语言包列表
        await _loadDownloadedLanguages();

        // 从可用列表中移除
        _availableLanguages.removeWhere(
          (pack) => pack.code == languagePack.code,
        );

        notifyListeners();
        return true;
      } else {
        throw Exception('下载失败: ${response.statusCode}');
      }
    } catch (e) {
      print('下载语言包失败: $e');
      return false;
    }
  }

  // 删除语言包
  Future<bool> deleteLanguagePack(String languageCode) async {
    if (DEFAULT_LANGUAGES.containsKey(languageCode)) {
      return false;
    }

    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
        '${directory.path}/$DOWNLOADED_LANGUAGE_PATH/$languageCode.json',
      );

      if (await file.exists()) {
        await file.delete();

        // 移除版本信息
        final infoFile = File(
          '${directory.path}/$DOWNLOADED_LANGUAGE_PATH/$LANGUAGE_INFO_FILE',
        );
        if (await infoFile.exists()) {
          final content = await infoFile.readAsString();
          final info = json.decode(content);
          info.remove(languageCode);
          await infoFile.writeAsString(json.encode(info));
        }

        _downloadedLanguages.removeWhere((pack) => pack.code == languageCode);

        if (_currentLanguage == languageCode) {
          await changeLanguage('zh_CN');
        }

        notifyListeners();
        return true;
      }
    } catch (e) {
      print('删除语言包失败: $e');
    }
    return false;
  }
}
