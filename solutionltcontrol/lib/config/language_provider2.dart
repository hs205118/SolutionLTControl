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
import 'package:path/path.dart' as path; // 添加path包导入
import 'language_pack.dart';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:ui' as ui;
import 'package:path/path.dart' as path;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:solutionltcontrol/config/app_config.dart';

class LanguageProvider2 extends ChangeNotifier {
  final DeviceInfoPlugin deviceInfoPlugin = DeviceInfoPlugin();
  String packageType = "languages";
  String _currentLanguage = 'zh_CN';
  Map<String, String> _currentLanguageData = {};
  List<Language2Pack> _availableLanguages = [];
  List<Language2Pack> _downloadedLanguages = [];
  List<Language2Pack> _supportedLanguages = []; // 支持的语言包列表

  // 语言包文件路径
  static const String ASSETS_LANGUAGE_PATH = 'assets/languages';

  String get currentLanguage => _currentLanguage;
  Map<String, String> get currentLanguageData => _currentLanguageData;
  List<Language2Pack> get availableLanguages => _availableLanguages;
  List<Language2Pack> get downloadedLanguages => _downloadedLanguages;
  List<Language2Pack> get supportedLanguages => _supportedLanguages; // 新增getter

  LanguageProvider2();

  // 初始化语言设置
  Future<void> initialize() async {
    await _loadSupportedLanguages(); // 先加载支持的语言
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

  bool _languageExists(String code) {
    return _supportedLanguages.any((pack) => pack.code == code);
  }

  // 加载支持的语言包（从assets读取）
  Future<void> _loadSupportedLanguages() async {
    _supportedLanguages.clear();
    _downloadedLanguages.clear();

    try {
      // 加载外部下载的语言包
      await _loadExternalLanguages();

      // 读取assets中的语言包
      final manifestContent = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> manifestMap = json.decode(manifestContent);

      // 过滤出语言包文件
      final languageFiles = manifestMap.keys
          .where(
            (String key) =>
                key.startsWith(ASSETS_LANGUAGE_PATH) && key.endsWith('.json'),
          )
          .toList();

      print('发现的语言包文件: $languageFiles');

      for (String filePath in languageFiles) {
        try {
          final content = await rootBundle.loadString(filePath);
          final data = json.decode(content);
          if (data['verify_tag'] != 'Language') {
            continue;
          }

          final fileName = path.basename(filePath); // 使用path.basename获取文件名
          final langCode = path.basenameWithoutExtension(
            filePath,
          ); // 使用path.basenameWithoutExtension获取无扩展名的文件名
          if (_languageExists(langCode)) {
            print('跳过已存在于assets中的语言包: $langCode');
            continue;
          }

          final languagePack = Language2Pack(
            code: langCode,
            name:
                data['language_name'] as String? ??
                _getFallbackLanguageName(langCode),
            version:
                data['language_version'] as String? ?? '1.0.0', // 直接从JSON读取版本
            uId: data['uId'] as String? ?? '',
            isDefault: true, // assets中的都是默认支持的
            isDownloaded: true,
            localVersion:
                data['language_version'] as String? ?? '1.0.0', // 本地版本也是从JSON读取
          );

          _supportedLanguages.add(languagePack);
          _downloadedLanguages.add(languagePack);

          print(
            '加载语言包: ${languagePack.code} - ${languagePack.name} v${languagePack.version}',
          );
        } catch (e) {
          print('解析语言包文件失败 $filePath: $e');
        }
      }
    } catch (e) {
      print('加载支持的语言包失败: $e');
      // 如果加载失败，至少确保有中英文
      await _ensureBasicLanguages();
    }
  }

  // 加载外部下载的语言包
  Future<void> _loadExternalLanguages() async {
    try {
      final directory = await getPackagesDirectory();

      if (await directory.exists()) {
        await for (FileSystemEntity entity in directory.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            String fileName = path.basename(
              entity.path,
            ); // 使用path.basename获取文件名
            String langCode = path.basenameWithoutExtension(
              entity.path,
            ); // 使用path.basenameWithoutExtension获取语言代码

            print('处理外部语言包文件: ${entity.path}');
            print('文件名: $fileName, 语言代码: $langCode');

            if (_languageExists(langCode)) {
              print('跳过已存在于assets中的语言包: $langCode');
              continue;
            }

            // 从文件中获取语言包信息
            final languageInfo = await _getLanguageInfoFromFile(entity.path);
            if (languageInfo['verify_tag'] != 'Language') {
              print('跳过不匹配的外部文件: ${entity.path}');
              continue;
            }

            final languagePack = Language2Pack(
              code: langCode,
              name: languageInfo['name'] ?? langCode,
              version: languageInfo['version'] ?? '1.0.0', // 从JSON文件读取版本
              uId: languageInfo['uId'] ?? '',
              isDefault: false, // 外部下载的不是默认的
              isDownloaded: true,
              localVersion: languageInfo['version'] ?? '1.0.0', // 本地版本也从JSON读取
            );

            _supportedLanguages.add(languagePack);
            _downloadedLanguages.add(languagePack);

            print(
              '加载外部语言包: ${languagePack.code} - ${languagePack.name} v${languagePack.version}',
            );
          }
        }
      }
    } catch (e) {
      print('加载外部语言包失败: $e');
    }
  }

  // 确保基本语言包存在
  Future<void> _ensureBasicLanguages() async {
    // 如果没有找到任何语言包，创建基本的中英文配置
    if (_supportedLanguages.isEmpty) {
      _supportedLanguages.addAll([
        Language2Pack(
          code: 'zh_CN',
          name: '简体中文',
          version: '1.0.0', // 默认版本
          uId: '',
          isDefault: true,
          isDownloaded: true,
          localVersion: '1.0.0', // 本地版本与版本一致
        ),
        Language2Pack(
          code: 'en_US',
          name: 'English',
          version: '1.0.0', // 默认版本
          uId: '',
          isDefault: true,
          isDownloaded: true,
          localVersion: '1.0.0', // 本地版本与版本一致
        ),
      ]);
      _downloadedLanguages.addAll(_supportedLanguages);
      print('创建基本语言包配置');
    }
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
        // 根据系统区域决定默认语言
        _currentLanguage = _getDefaultLanguageByRegion();
      }
    }

    await prefs.setString('current_language', _currentLanguage);
    print('当前使用语言: $_currentLanguage');
  }

  // 根据区域获取默认语言
  String _getDefaultLanguageByRegion() {
    Locale systemLocale = ui.window.locale;
    String? countryCode = systemLocale.countryCode;

    // 中国、新加坡、台湾、香港使用中文
    if (countryCode == 'CN' ||
        countryCode == 'SG' ||
        countryCode == 'TW' ||
        countryCode == 'HK') {
      return 'zh_CN';
    }

    // 其他国家使用英文
    return 'en_US';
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
    return _supportedLanguages.any((pack) => pack.code == languageCode);
  }

  Future<Directory> getLanguagesDirectory() async {
    final String path = ASSETS_LANGUAGE_PATH;
    return Directory(path);
  }

  // 获取Android版本
  Future<int> _getAndroidVersion() async {
    if (Platform.isAndroid) {
      var androidInfo = await deviceInfoPlugin.androidInfo;
      return androidInfo.version.sdkInt;
    }
    return 0;
  }

  // 请求存储权限
  Future<bool> _requestStoragePermission() async {
    if (Platform.isAndroid) {
      PermissionStatus status = await Permission.storage.status;

      if (!status.isGranted) {
        status = await Permission.storage.request();
      }

      // Android 11+ 需要管理外部存储权限
      if (Platform.isAndroid) {
        final deviceInfo = await _getAndroidVersion();
        if (deviceInfo >= 30) {
          // Android 11 (API 30)
          PermissionStatus manageStatus =
              await Permission.manageExternalStorage.status;
          if (!manageStatus.isGranted) {
            manageStatus = await Permission.manageExternalStorage.request();
          }
          return manageStatus.isGranted;
        }
      }

      return status.isGranted;
    }
    return true; // iOS 不需要额外权限
  }

  // 获取存储目录
  Future<Directory> getPackagesDirectory() async {
    Directory directory;

    if (Platform.isAndroid) {
      // 请求权限
      bool hasPermission = await _requestStoragePermission();
      if (!hasPermission) {
        throw Exception('存储权限被拒绝，无法下载');
      }

      // 使用应用私有目录，避免权限问题
      directory = await getApplicationDocumentsDirectory();
      directory = Directory('${directory.path}/$packageType');
    } else {
      // iOS使用应用文档目录
      directory = await getApplicationDocumentsDirectory();
      directory = Directory('${directory.path}/$packageType');
    }

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    return directory;
  }

  // 从文件中获取语言包完整信息
  Future<Map<String, String>> _getLanguageInfoFromFile(String filePath) async {
    try {
      final file = File(filePath);
      final content = await file.readAsString();
      final data = json.decode(content);

      String langCode = path.basenameWithoutExtension(
        filePath,
      ); // 使用path.basenameWithoutExtension获取语言代码

      return {
        'name':
            data['language_name'] as String? ??
            _getFallbackLanguageName(langCode),
        'version': data['language_version'] as String? ?? '1.0.0',
        'uId': data['uId'] as String? ?? '',
      };
    } catch (e) {
      print('读取语言包文件失败 $filePath: $e');
      String langCode = path.basenameWithoutExtension(filePath);
      return {
        'name': _getFallbackLanguageName(langCode),
        'version': '1.0.0',
        'uId': '',
      };
    }
  }

  // 从语言包文件中获取语言名称（保留原方法兼容性）
  Future<String?> _getLanguageNameFromFile(String filePath) async {
    final info = await _getLanguageInfoFromFile(filePath);
    return info['name'];
  }

  // 获取备用语言名称
  String _getFallbackLanguageName(String languageCode) {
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

      // 优先从外部文件加载（更新的版本）
      final directory = await getLanguagesDirectory();
      final externalFile = File('${directory.path}/$_currentLanguage.json');

      if (await externalFile.exists()) {
        // 使用外部下载的语言包（可能是更新版本）
        content = await externalFile.readAsString();
        print('使用外部语言包: $_currentLanguage');
      } else {
        // 回退到assets中的默认语言包
        try {
          content = await rootBundle.loadString(
            '$ASSETS_LANGUAGE_PATH/$_currentLanguage.json',
          );
          print('使用默认语言包: $_currentLanguage');
        } catch (e) {
          throw Exception('找不到语言包文件: $_currentLanguage');
        }
      }

      final data = json.decode(content);
      _currentLanguageData = Map<String, String>.from(data);
      print('语言数据加载成功: $_currentLanguage');
    } catch (e) {
      print('加载语言包失败: $e');
      // 回退机制
      if (_currentLanguage != 'zh_CN' && _currentLanguage != 'en_US') {
        print('回退到默认语言');
        _currentLanguage = _getDefaultLanguageByRegion();
        await _loadCurrentLanguageData();
      } else {
        // 如果连默认语言都加载失败，使用空数据
        _currentLanguageData = {};
        print('使用空语言数据');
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

    print('切换语言: $_currentLanguage -> $languageCode');

    _currentLanguage = languageCode;
    await _loadCurrentLanguageData();

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_language', languageCode);

    notifyListeners();
    print('语言切换完成: $languageCode');
  }

  // 从服务器获取可用语言包
  Future<void> fetchAvailableLanguages() async {
    try {
      final response = await http
          .get(
            Uri.parse(
              AppConfig.instance.urlServer + '/api/languages/getLanguaes',
            ),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        final jsonMap = json.decode(response.body);
        if (jsonMap['success'] == true) {
          List<dynamic> list = jsonMap['data'];

          List<Language2Pack> serverLanguages = list
              .map((lang) => Language2Pack.fromJson(lang))
              .toList();

          _availableLanguages.clear();

          // 对比服务器语言包和本地语言包
          for (Language2Pack serverPack in serverLanguages) {
            Language2Pack? localPack = _supportedLanguages
                .where((pack) => pack.code == serverPack.code)
                .firstOrNull;

            if (localPack == null) {
              // 本地没有这个语言包，添加到可下载列表
              _availableLanguages.add(serverPack);
              print('可下载语言包: ${serverPack.code} - ${serverPack.name}');
            } else if (localPack.localVersion != null) {
              // 本地有但不是默认语言包，检查版本
              if (Language2Pack.compareVersions(
                    serverPack.version,
                    localPack.localVersion!,
                  ) >
                  0) {
                // 服务器版本更新，添加到可升级列表
                serverPack.isDownloaded = true;
                serverPack.localVersion = localPack.localVersion;
                _availableLanguages.add(serverPack);
                print('可更新语言包: ${serverPack.code} - ${serverPack.name}');
              }
            }
          }

          notifyListeners();
          print('获取到 ${_availableLanguages.length} 个可用语言包');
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
  Future<bool> downloadLanguagePack(Language2Pack languagePack) async {
    try {
      final response = await http
          .get(
            Uri.parse(
              AppConfig.instance.urlServer +
                  '/api/languages/download/${languagePack.uId}',
            ),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(Duration(seconds: 60));

      if (response.statusCode == 200) {
        //校验数据
        final responseData = json.decode(response.body);
        // 验证下载的文件类型
        final verifyTag = responseData['verify_tag'] as String?;
        if (verifyTag != "Language") {
          throw Exception('下载的文件类型不匹配');
        }
        final directory = await getPackagesDirectory();

        if (!await directory.exists()) {
          await directory.create(recursive: true);
        }

        final file = File('${directory.path}/${languagePack.code}.json');
        await file.writeAsString(response.body);

        // 重新完整加载支持的语言包（这样可以避免重复）
        await _loadSupportedLanguages();

        // 从可用列表中移除已下载的语言包
        _availableLanguages.removeWhere(
          (pack) => pack.code == languagePack.code,
        );

        // 通知监听器更新UI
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
    // 检查是否是默认语言包
    Language2Pack? pack = _supportedLanguages
        .where((pack) => pack.code == languageCode)
        .firstOrNull;

    if (pack?.isDefault == true) {
      print('不能删除默认语言包: $languageCode');
      return false;
    }

    try {
      final directory = await getLanguagesDirectory();
      final file = File(
        path.join(directory.path, '$languageCode.json'),
      ); // 使用path.join拼接路径

      if (await file.exists()) {
        await file.delete();

        // 从支持的语言列表中移除
        _supportedLanguages.removeWhere((pack) => pack.code == languageCode);
        _downloadedLanguages.removeWhere((pack) => pack.code == languageCode);

        if (_currentLanguage == languageCode) {
          await changeLanguage(_getDefaultLanguageByRegion());
        }

        notifyListeners();
        print('语言包 $languageCode 删除成功');
        return true;
      }
    } catch (e) {
      print('删除语言包失败: $e');
    }
    return false;
  }

  // 刷新语言包列表（供外部调用）
  Future<void> refreshLanguagePacks() async {
    await _loadSupportedLanguages();
    notifyListeners();
  }

  // 调试方法：打印当前语言包状态
  void debugPrintLanguagePacks() {
    print('=== 语言包状态调试 ===');
    print('支持的语言包数量: ${_supportedLanguages.length}');
    for (var pack in _supportedLanguages) {
      print('  - ${pack.code}: ${pack.name} (默认: ${pack.isDefault})');
    }
    print('已下载语言包数量: ${_downloadedLanguages.length}');
    for (var pack in _downloadedLanguages) {
      print('  - ${pack.code}: ${pack.name} (默认: ${pack.isDefault})');
    }
    print('可用下载语言包数量: ${_availableLanguages.length}');
    for (var pack in _availableLanguages) {
      print('  - ${pack.code}: ${pack.name}');
    }
    print('==================');
  }
}
