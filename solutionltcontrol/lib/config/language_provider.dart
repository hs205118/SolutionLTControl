import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

// 语言包管理器 - 基于文件系统
class LanguageProvider extends ChangeNotifier {
  String _currentLanguage = 'zh_CN';
  Map<String, String> _currentLanguageData = {};
  List<LanguagePack> _availableLanguages = [];
  List<LanguagePack> _downloadedLanguages = [];

  // 语言包文件路径
  static const String ASSETS_LANGUAGE_PATH = 'assets/languages';
  static const String DOWNLOADED_LANGUAGE_PATH = 'languages';

  String get currentLanguage => _currentLanguage;
  Map<String, String> get currentLanguageData => _currentLanguageData;
  List<LanguagePack> get availableLanguages => _availableLanguages;
  List<LanguagePack> get downloadedLanguages => _downloadedLanguages;

  // 默认支持的语言（这些语言包放在assets中）
  static const List<String> DEFAULT_LANGUAGES = ['zh_CN', 'en_US'];

  LanguageProvider();

  // 初始化语言设置
  Future<void> initialize() async {
    await _loadDownloadedLanguages();
    await _determineCurrentLanguage();
    await _loadCurrentLanguageData();
  }

  // 确定当前应该使用的语言
  Future<void> _determineCurrentLanguage() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? savedLanguage = prefs.getString('current_language');

    if (savedLanguage != null && await _isLanguageAvailable(savedLanguage)) {
      // 使用已保存的语言设置
      _currentLanguage = savedLanguage;
    } else {
      // 根据系统语言设置
      String systemLanguage = _getSystemLanguage();
      if (await _isLanguageAvailable(systemLanguage)) {
        _currentLanguage = systemLanguage;
      } else {
        // 默认使用中文
        _currentLanguage = 'zh_CN';
      }
    }

    // 保存当前语言设置
    await prefs.setString('current_language', _currentLanguage);
  }

  // 获取系统语言
  String _getSystemLanguage() {
    Locale systemLocale = ui.window.locale;
    String languageCode = systemLocale.languageCode;
    String? countryCode = systemLocale.countryCode;

    // 将系统语言转换为我们的语言代码格式
    if (languageCode == 'zh') {
      if (countryCode == 'CN' || countryCode == 'SG') {
        return 'zh_CN';
      } else if (countryCode == 'TW' || countryCode == 'HK') {
        return 'zh_TW';
      }
      return 'zh_CN'; // 默认简体中文
    } else if (languageCode == 'en') {
      return 'en_US';
    } else if (languageCode == 'ja') {
      return 'ja_JP';
    } else if (languageCode == 'ko') {
      return 'ko_KR';
    }

    return 'zh_CN'; // 其他语言默认中文
  }

  // 检查语言是否可用
  Future<bool> _isLanguageAvailable(String languageCode) async {
    // 检查是否是默认语言（在assets中）
    if (DEFAULT_LANGUAGES.contains(languageCode)) {
      return true;
    }

    // 检查是否已下载
    return _downloadedLanguages.any((pack) => pack.code == languageCode);
  }

  // 加载已下载的语言包列表
  Future<void> _loadDownloadedLanguages() async {
    _downloadedLanguages.clear();

    // 添加默认语言
    for (String langCode in DEFAULT_LANGUAGES) {
      _downloadedLanguages.add(
        LanguagePack(
          code: langCode,
          name: await _getLanguageName(langCode),
          isDefault: true,
          isDownloaded: true,
        ),
      );
    }

    try {
      // 扫描下载目录中的语言包
      final directory = await getApplicationDocumentsDirectory();
      final languagesDir = Directory(
        '${directory.path}/$DOWNLOADED_LANGUAGE_PATH',
      );

      if (await languagesDir.exists()) {
        await for (FileSystemEntity entity in languagesDir.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            String fileName = entity.path.split('/').last;
            String langCode = fileName.replaceAll('.json', '');

            if (!DEFAULT_LANGUAGES.contains(langCode)) {
              String langName =
                  await _getLanguageNameFromFile(entity.path) ?? langCode;
              _downloadedLanguages.add(
                LanguagePack(
                  code: langCode,
                  name: langName,
                  isDefault: false,
                  isDownloaded: true,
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
  Future<String> _getLanguageName(String languageCode) async {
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

      if (DEFAULT_LANGUAGES.contains(_currentLanguage)) {
        // 从assets加载默认语言包
        content = await rootBundle.loadString(
          '$ASSETS_LANGUAGE_PATH/$_currentLanguage.json',
        );
      } else {
        // 从下载目录加载语言包
        final directory = await getApplicationDocumentsDirectory();
        final file = File(
          '${directory.path}/$DOWNLOADED_LANGUAGE_PATH/$_currentLanguage.json',
        );
        content = await file.readAsString();
      }

      final data = json.decode(content);
      _currentLanguageData = Map<String, String>.from(data);
    } catch (e) {
      print('加载语言包失败: $e');
      // fallback到中文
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

  // 获取当前语言的本地化标识
  String getCurrentLocale() {
    if (_currentLanguage.contains('_')) {
      return _currentLanguage.split('_')[0];
    }
    return _currentLanguage;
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
      final response = await http.get(
        Uri.parse('http://your-api-url/api/languages'), // 替换为你的API地址
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        _availableLanguages = (data['languages'] as List)
            .map((lang) => LanguagePack.fromJson(lang))
            .where(
              (pack) => !_downloadedLanguages.any(
                (downloaded) => downloaded.code == pack.code,
              ),
            )
            .toList();
        notifyListeners();
      }
    } catch (e) {
      print('获取语言包列表失败: $e');
    }
  }

  // 下载语言包
  Future<bool> downloadLanguagePack(LanguagePack languagePack) async {
    try {
      final response = await http.get(
        Uri.parse('http://your-api-url/api/languages/${languagePack.code}'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final directory = await getApplicationDocumentsDirectory();
        final languagesDir = Directory(
          '${directory.path}/$DOWNLOADED_LANGUAGE_PATH',
        );

        // 确保目录存在
        if (!await languagesDir.exists()) {
          await languagesDir.create(recursive: true);
        }

        final file = File('${languagesDir.path}/${languagePack.code}.json');
        await file.writeAsString(response.body);

        // 添加到已下载列表
        languagePack.isDownloaded = true;
        _downloadedLanguages.add(languagePack);

        // 从可用列表中移除
        _availableLanguages.removeWhere(
          (pack) => pack.code == languagePack.code,
        );

        notifyListeners();
        return true;
      }
    } catch (e) {
      print('下载语言包失败: $e');
    }
    return false;
  }

  // 删除语言包
  Future<bool> deleteLanguagePack(String languageCode) async {
    if (DEFAULT_LANGUAGES.contains(languageCode)) {
      return false; // 不能删除默认语言包
    }

    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
        '${directory.path}/$DOWNLOADED_LANGUAGE_PATH/$languageCode.json',
      );

      if (await file.exists()) {
        await file.delete();

        // 从已下载列表中移除
        _downloadedLanguages.removeWhere((pack) => pack.code == languageCode);

        // 如果删除的是当前语言，切换到中文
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

// 语言包模型
class LanguagePack {
  final String code;
  final String name;
  final String? version;
  final bool isDefault;
  bool isDownloaded;

  LanguagePack({
    required this.code,
    required this.name,
    this.version,
    this.isDefault = false,
    this.isDownloaded = false,
  });

  factory LanguagePack.fromJson(Map<String, dynamic> json) {
    return LanguagePack(
      code: json['code'],
      name: json['name'],
      version: json['version'],
      isDefault: json['isDefault'] ?? false,
      isDownloaded: json['isDownloaded'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'name': name,
      'version': version,
      'isDefault': isDefault,
      'isDownloaded': isDownloaded,
    };
  }
}
