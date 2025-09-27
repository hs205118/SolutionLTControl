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
import '../core/utils/log.dart';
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
import 'download_base_pack.dart';

abstract class DownloadBaseProvider<T extends DownloadBasePack>
    extends ChangeNotifier {
  //获取设备信息
  final DeviceInfoPlugin deviceInfoPlugin = DeviceInfoPlugin();

  //对外提供给个人中心支持的语言使用
  List<T> _availablePackages = [];

  ///下载页面可用于下载的数据包，这个包会带uId方便下载
  List<T> _downloadedPackages = [];

  List<T> get availablePackages => _availablePackages;
  List<T> get downloadedPackages => _downloadedPackages;

  // 抽象属性和方法
  String get verifyTag; // 'languages' 或 'configs'
  String get assetsPath; // assets路径
  String get apiEndpointGetPacket; // API端点获取支持的文件列表
  String get apiEndpointDownloadPacket;

  String _appConfigPathName = 'LTControl';

  DownloadBaseProvider();

  // 初始化
  Future<void> initialize() async {
    await _loadSupportedPackages();
    await _determineCurrentPackage();
    await _loadCurrentPackageData();
  }

  // 加载支持的包， 先加载下载的语言包
  Future<void> _loadSupportedPackages() async {
    _availablePackages.clear();

    try {
      // 加载外部下载的包
      await _loadExternalPackages();

      // 读取assets中的包
      final manifestContent = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> manifestMap = json.decode(manifestContent);
      Log.i('manifestMap: $manifestMap');
      final packageFiles = manifestMap.keys
          .where(
            (String key) => key.startsWith(assetsPath) && key.endsWith('.json'),
          )
          .toList();

      Log.i('发现的内部${verifyTag}文件: $packageFiles');

      for (String filePath in packageFiles) {
        _addPackages(filePath);
      }
    } catch (e, st) {
      Log.e("加载支持的${verifyTag}失败", error: e, stackTrace: st);
    }
  }

  Future<void> _addPackages(String filePath) async {
    try {
      final content = await rootBundle.loadString(filePath);
      final data = json.decode(content);
      if (data == null) {
        return;
      }
      dynamic package = createPackage(data);
      if (package == null) {
        return;
      }

      _availablePackages.add(package);
    } catch (e, st) {
      Log.e('解析${verifyTag}文件失败 $filePath', error: e, stackTrace: st);
    }
  }

  T createPackage(dynamic data);

  T createPackageFromJson(Map<String, dynamic> json);

  // 加载外部下载的包
  Future<void> _loadExternalPackages() async {
    try {
      //获取外部存储的目录
      final directory = await getPackagesDirectory();

      if (await directory.exists()) {
        await for (FileSystemEntity entity in directory.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            Log.i('发现外部文件：' + entity.path);
            _addPackages(entity.path);
          }
        }
      }
    } catch (e, st) {
      Log.e("_loadExternalPackages异常", error: e, stackTrace: st);
    }
  }

  // 获取存储目录
  Future<Directory> getPackagesDirectory() async {
    Directory directory;

    if (Platform.isAndroid) {
      // 请求权限
      bool hasPermission = await _requestStoragePermission();
      if (!hasPermission) {
        throw Exception('存储权限被拒绝，无法下载$verifyTag');
      }

      // 使用应用私有目录，避免权限问题
      directory = await getApplicationDocumentsDirectory();
      directory = Directory('${directory.path}/$_appConfigPathName/$verifyTag');
    } else {
      // iOS使用应用文档目录
      directory = await getApplicationDocumentsDirectory();
      directory = Directory('${directory.path}/$_appConfigPathName/$verifyTag');
    }

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    return directory;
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

  // 获取Android版本
  Future<int> _getAndroidVersion() async {
    if (Platform.isAndroid) {
      var androidInfo = await deviceInfoPlugin.androidInfo;
      return androidInfo.version.sdkInt;
    }
    return 0;
  }

  Future<Map<String, String>> _getPackageInfoFromFile(String filePath) async {
    try {
      final file = File(filePath);
      final content = await file.readAsString();
      final data = json.decode(content);

      String packageCode = path.basenameWithoutExtension(filePath);

      return {
        'name': data['Name'] as String? ?? '',
        'version': data['Version'] as String? ?? '',
        'verifyTag': data['verifyTag'] as String? ?? '',
      };
    } catch (e) {
      throw Exception('读取${verifyTag}文件失败 $filePath: $e');
    }
  }

  // 确定当前包
  Future<void> _determineCurrentPackage() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    //String? savedPackage = prefs.getString(preferenceKey);

    ////if (savedPackage != null && await _isPackageAvailable(savedPackage)) {
    //  _currentPackage = savedPackage;
    //} else {
    //  _currentPackage = _getDefaultPackage();
    //}

    //await prefs.setString(preferenceKey, _currentPackage);
    //print('当前使用${packageType}: $_currentPackage');
  }

  // 加载当前包数据
  Future<void> _loadCurrentPackageData() async {
    /*
    try {
      String content;
      final directory = await getPackagesDirectory();
      final externalFile = File('${directory.path}/$_currentPackage.json');

      if (await externalFile.exists()) {
        content = await externalFile.readAsString();
        print('使用外部${packageType}: $_currentPackage');
      } else {
        try {
          content = await rootBundle.loadString(
            '$assetsPath/$_currentPackage.json',
          );
          print('使用默认${verifyTag}: $_currentPackage');
        } catch (e) {
          throw Exception('找不到${verifyTag}文件: $_currentPackage');
        }
      }

      final data = json.decode(content);

      // 验证文件类型
      final verifyTag = data['verify_tag'] as String?;
      if (verifyTag != (verifyTag == 'languages' ? 'Language' : 'Config')) {
        throw Exception('文件类型不匹配: $verifyTag');
      }

      _currentPackageData = Map<String, String>.from(data);
      print('${verifyTag}数据加载成功: $_currentPackage');
    } catch (e) {
      print('加载${verifyTag}失败: $e');
      _currentPackageData = {};
    }
    */
  }

  // 去请求服务器获取可用包
  Future<bool> fetchAvailablePackages() async {
    try {
      final response = await http
          .get(
            Uri.parse('${AppConfig.instance.urlServer}$apiEndpointGetPacket'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        final jsonMap = json.decode(response.body);
        if (jsonMap['Success'] == true) {
          List<dynamic> list = jsonMap['data'];

          List<T> serverPackages = list
              .map((pack) => createPackageFromJson(pack))
              .toList();

          _availablePackages.clear();

          for (T serverPack in serverPackages) {
            T? localPack = _supportedPackages
                .where((pack) => pack.code == serverPack.code)
                .firstOrNull;

            if (localPack == null) {
              _availablePackages.add(serverPack);
            } else if (localPack.localVersion != null) {
              if (DownloadBasePack.compareVersions(
                    serverPack.version,
                    localPack.localVersion!,
                  ) >
                  0) {
                T updatedPack =
                    serverPack.copyWith(
                          isDownloaded: true,
                          localVersion: localPack.localVersion,
                        )
                        as T;
                _availablePackages.add(updatedPack);
              }
            }
          }

          notifyListeners();

          return true;
        }
        Log.w("fetchAvailablePackages 返回内容失败");
      }
      Log.w("fetchAvailablePackages 失败");
      return false;
    } catch (e, st) {
      Log.e("fetchAvailablePackages", error: e, stackTrace: st);
      return false;
    }
  }

  // 下载包
  Future<bool> downloadPackage(T package) async {
    try {
      // 检查存储权限
      bool hasPermission = await _requestStoragePermission();
      if (!hasPermission) {
        throw Exception('存储权限被拒绝');
      }

      final response = await http
          .get(
            Uri.parse(
              '${AppConfig.instance.urlServer}${apiEndpointDownloadPacket}/${package.uId}',
            ),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(Duration(seconds: 60));

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        if (responseData == null) {
          throw Exception('文件内容错误');
        }
        // 验证下载的文件类型
        final curVerifyTag = responseData['VerifyTag'] as String?;
        if (curVerifyTag != verifyTag) {
          throw Exception('下载的文件类型不匹配');
        }

        final directory = await getPackagesDirectory();
        final file = File(
          '${directory.path}/$_appConfigPathName/${package.code}.json',
        );
        await file.writeAsString(response.body);

        await _loadSupportedPackages();

        _availablePackages.removeWhere((pack) => pack.code == package.code);
        notifyListeners();

        return true;
      }
    } catch (e) {}
    return false;
  }
}
