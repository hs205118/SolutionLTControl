import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import '../core/utils/log.dart';
import 'download_base_pack.dart';

abstract class DownloadBaseProvider<T extends DownloadBasePack>
    extends ChangeNotifier {
  // 获取设备信息
  final DeviceInfoPlugin deviceInfoPlugin = DeviceInfoPlugin();

  // 对外提供给个人中心支持的数据包使用
  List<T> _availablePackages = [];

  /// 下载页面可用于下载的数据包，这个包会带uId方便下载
  List<T> _downloadedPackages = [];

  /// 所有支持的数据包列表（包括内置和下载的）
  List<T> _supportedPackages = [];

  //List<T> get availablePackages => _availablePackages;
  List<T> get downloadedPackages => _downloadedPackages;
  List<T> get supportedPackages => _supportedPackages;

  // 抽象属性和方法
  String get verifyTag; // 'Language' 或 'Config' 等
  String get assetsPath; // assets路径
  String get apiEndpointGetPacket; // API端点获取支持的文件列表
  String get apiEndpointDownloadPacket; // API端点下载文件
  ///当前对应的语言code  zh_CN  配置文件和多语言都是这个
  ///在子类中去从配置文件读取
  String getLanguageCode(UserConfigProvider userConfigProvider);

  //更新语言
  Future<bool> setCurrentLanguageCode(
    String curLanguageCode,
    UserConfigProvider userConfigProvider,
  );

  final String _appConfigPathName = 'LTControl';

  DownloadBaseProvider() {
    Log.i('DownloadBaseProvider: 初始化 $verifyTag 提供者');
  }

  // 初始化
  Future<bool> initialize(UserConfigProvider userConfigProvider) async {
    try {
      await loadSupportedPackages();
      await _determineCurrentPackage();
      return await loadCurrentPackageData(userConfigProvider);
    } catch (e, st) {
      Log.e('DownloadBaseProvider.initialize: 初始化失败', error: e, stackTrace: st);
      return false;
    }
  }

  // 加载支持的包，先加载下载的包，再加载内置的包
  Future<void> loadSupportedPackages() async {
    Log.i('DownloadBaseProvider._loadSupportedPackages: 开始加载支持的 $verifyTag 包');

    _availablePackages.clear();
    _supportedPackages.clear();

    try {
      // 加载外部下载的包
      await _loadExternalPackages();

      // 读取assets中的包
      final manifestContent = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> manifestMap = json.decode(manifestContent);
      Log.i('DownloadBaseProvider._loadSupportedPackages: 读取AssetManifest成功');

      final packageFiles = manifestMap.keys
          .where(
            (String key) => key.startsWith(assetsPath) && key.endsWith('.json'),
          )
          .toList();

      Log.i(
        'DownloadBaseProvider._loadSupportedPackages: 发现的内部 $verifyTag 文件: $packageFiles',
      );

      for (String filePath in packageFiles) {
        await _addPackageFromAssets(filePath);
      }

      Log.i(
        'DownloadBaseProvider._loadSupportedPackages: 共加载了 ${_supportedPackages.length} 个 $verifyTag 包',
      );

      // 打印每个包的信息
      for (final pack in _supportedPackages) {
        Log.i('  - $verifyTag 包: ${pack.code} (${pack.name}) v${pack.version}');
      }
    } catch (e, st) {
      Log.e(
        "DownloadBaseProvider._loadSupportedPackages: 加载支持的 $verifyTag 失败",
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<T?> getConfig(UserConfigProvider userConfigProvider) async {
    var vConfig = _supportedPackages
        .where((curPack) => curPack.code == getLanguageCode(userConfigProvider))
        .firstOrNull;
    return vConfig;
  }

  // 从Assets添加包
  Future<void> _addPackageFromAssets(String filePath) async {
    Log.i('DownloadBaseProvider._addPackageFromAssets: 开始处理文件 $filePath');

    try {
      final content = await rootBundle.loadString(filePath);
      final data = json.decode(content);

      if (data == null) {
        Log.w(
          'DownloadBaseProvider._addPackageFromAssets: 文件内容为null: $filePath',
        );
        return;
      }

      // 验证文件类型
      final String? fileVerifyTag = data['VerifyTag'] as String?;
      if (fileVerifyTag != null && fileVerifyTag != verifyTag) {
        Log.w(
          'DownloadBaseProvider._addPackageFromAssets: 文件类型不匹配，期望: $verifyTag，实际: $fileVerifyTag，文件: $filePath',
        );
        return;
      }

      T? package = createPackage(data);
      if (package == null) {
        Log.w('DownloadBaseProvider._addPackageFromAssets: 创建包失败: $filePath');
        return;
      }

      //如果这个包已经添加过
      var vFind = _supportedPackages
          .where((curPack) => curPack.code == package.code)
          .firstOrNull;
      if (vFind == null) {
        //如果扩展有，则默认语言的不添加
        package.setFilePath(filePath);
        _supportedPackages.add(package);
      } else {
        // 包已存在：比较版本，若新的版本更高则替换已有包
        try {
          final cmp = DownloadBasePack.compareVersions(
            package.version,
            vFind.version ?? '',
          );
          if (cmp > 0) {
            // 移除旧包并加入新包（保留 filePath 指向内置资源）
            _supportedPackages.removeWhere((p) => p.code == vFind!.code);
            package.setFilePath(filePath);
            _supportedPackages.add(package);
          } else {
            Log.i(
              'DownloadBaseProvider._addPackageFromAssets: 本地已存在相同或更高版本 ${package.code} v${vFind.version}，跳过添加',
            );
          }
        } catch (e) {}
      }

      Log.i(
        'DownloadBaseProvider._addPackageFromAssets: 成功添加内置包: ${package.code}',
      );
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider._addPackageFromAssets: 解析 $verifyTag 文件失败 $filePath',
        error: e,
        stackTrace: st,
      );
    }
  }

  // 从外部文件添加包
  Future<void> _addPackageFromFile(String filePath) async {
    Log.i('DownloadBaseProvider._addPackageFromFile: 开始处理外部文件 $filePath');

    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Log.w('DownloadBaseProvider._addPackageFromFile: 文件不存在: $filePath');
        return;
      }

      final content = await file.readAsString();
      final data = json.decode(content);

      if (data == null) {
        Log.w('DownloadBaseProvider._addPackageFromFile: 文件内容为null: $filePath');
        return;
      }

      // 验证文件类型
      final String? fileVerifyTag = data['VerifyTag'] as String?;
      if (fileVerifyTag != null && fileVerifyTag != verifyTag) {
        Log.w(
          'DownloadBaseProvider._addPackageFromFile: 文件类型不匹配，期望: $verifyTag，实际: $fileVerifyTag，文件: $filePath',
        );
        return;
      }

      T? package = createPackage(data);
      if (package == null) {
        Log.w('DownloadBaseProvider._addPackageFromFile: 创建包失败: $filePath');
        return;
      }
      package.setFilePath(filePath);
      package.isInternFile = false;
      _supportedPackages.add(package);

      Log.i(
        'DownloadBaseProvider._addPackageFromFile: 成功添加外部包: ${package.code} v${package.version}',
      );
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider._addPackageFromFile: 解析外部 $verifyTag 文件失败 $filePath',
        error: e,
        stackTrace: st,
      );
    }
  }

  // 抽象方法：创建包实例
  T? createPackage(dynamic data);

  // 抽象方法：从JSON创建包实例
  T createPackageFromJson(Map<String, dynamic> json);

  // 加载外部下载的包
  Future<void> _loadExternalPackages() async {
    Log.i('DownloadBaseProvider._loadExternalPackages: 开始加载外部 $verifyTag 包');

    try {
      // 获取外部存储的目录
      final directory = await getPackagesDirectory();

      if (await directory.exists()) {
        final List<FileSystemEntity> files = await directory.list().toList();
        Log.i(
          'DownloadBaseProvider._loadExternalPackages: 外部目录存在，找到 ${files.length} 个文件',
        );

        for (FileSystemEntity entity in files) {
          if (entity is File && entity.path.endsWith('.json')) {
            Log.i(
              'DownloadBaseProvider._loadExternalPackages: 发现外部文件：${entity.path}',
            );
            await _addPackageFromFile(entity.path);
          }
        }
      } else {
        Log.i('DownloadBaseProvider._loadExternalPackages: 外部目录不存在');
      }
    } catch (e, st) {
      Log.e(
        "DownloadBaseProvider._loadExternalPackages: 异常",
        error: e,
        stackTrace: st,
      );
    }
  }

  // 获取存储目录
  Future<Directory> getPackagesDirectory() async {
    Log.i('DownloadBaseProvider.getPackagesDirectory: 获取 $verifyTag 存储目录');

    Directory directory;

    try {
      if (Platform.isAndroid) {
        // 请求权限
        bool hasPermission = await _requestStoragePermission();
        if (!hasPermission) {
          Log.e('DownloadBaseProvider.getPackagesDirectory: 存储权限被拒绝');
          throw Exception('存储权限被拒绝，无法下载$verifyTag');
        }

        // 使用应用私有目录，避免权限问题
        directory = await getApplicationDocumentsDirectory();
        directory = Directory(
          '${directory.path}\\$_appConfigPathName\\$verifyTag',
        );
      } else {
        // iOS使用应用文档目录
        directory = await getApplicationDocumentsDirectory();
        directory = Directory(
          '${directory.path}\\$_appConfigPathName\\$verifyTag',
        );
      }

      if (!await directory.exists()) {
        await directory.create(recursive: true);
        Log.i(
          'DownloadBaseProvider.getPackagesDirectory: 创建目录: ${directory.path}',
        );
      }

      Log.i(
        'DownloadBaseProvider.getPackagesDirectory: 存储目录: ${directory.path}',
      );
      return directory;
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider.getPackagesDirectory: 获取存储目录失败',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  // 请求存储权限
  Future<bool> _requestStoragePermission() async {
    //保存在应用私有目录getApplicationDocumentsDirectory  不需要权限
    return true;
    /*
    Log.i('DownloadBaseProvider._requestStoragePermission: 开始请求存储权限');

    if (Platform.isAndroid) {
      try {
        PermissionStatus status = await Permission.storage.status;
        Log.i(
          'DownloadBaseProvider._requestStoragePermission: 当前存储权限状态: $status',
        );

        if (!status.isGranted) {
          status = await Permission.storage.request();
          Log.i(
            'DownloadBaseProvider._requestStoragePermission: 请求存储权限结果: $status',
          );
        }

        // Android 11+ 需要管理外部存储权限
        if (Platform.isAndroid) {
          final deviceInfo = await _getAndroidVersion();
          Log.i(
            'DownloadBaseProvider._requestStoragePermission: Android版本: $deviceInfo',
          );

          if (deviceInfo >= 30) {
            // Android 11 (API 30)
            PermissionStatus manageStatus =
                await Permission.manageExternalStorage.status;
            Log.i(
              'DownloadBaseProvider._requestStoragePermission: 管理外部存储权限状态: $manageStatus',
            );

            if (!manageStatus.isGranted) {
              manageStatus = await Permission.manageExternalStorage.request();
              Log.i(
                'DownloadBaseProvider._requestStoragePermission: 请求管理外部存储权限结果: $manageStatus',
              );
            }

            final bool granted = manageStatus.isGranted;
            Log.i(
              'DownloadBaseProvider._requestStoragePermission: 最终权限结果: $granted',
            );
            return granted;
          }
        }

        final bool granted = status.isGranted;
        Log.i(
          'DownloadBaseProvider._requestStoragePermission: 存储权限结果: $granted',
        );
        return granted;
      } catch (e, st) {
        Log.e(
          'DownloadBaseProvider._requestStoragePermission: 请求权限异常',
          error: e,
          stackTrace: st,
        );
        return false;
      }
    }

    Log.i('DownloadBaseProvider._requestStoragePermission: iOS平台，无需额外权限');
    return true; // iOS 不需要额外权限
    */
  }

  // 获取Android版本
  Future<int> _getAndroidVersion() async {
    try {
      if (Platform.isAndroid) {
        var androidInfo = await deviceInfoPlugin.androidInfo;
        final version = androidInfo.version.sdkInt;
        Log.i(
          'DownloadBaseProvider._getAndroidVersion: Android SDK版本: $version',
        );
        return version;
      }
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider._getAndroidVersion: 获取Android版本失败',
        error: e,
        stackTrace: st,
      );
    }
    return 0;
  }

  // 确定当前包（抽象方法，子类实现）
  Future<void> _determineCurrentPackage() async {
    Log.i('DownloadBaseProvider._determineCurrentPackage: 子类需要实现此方法');
    // 子类可以重写此方法来实现特定的逻辑
  }

  // 加载当前包数据（抽象方法，子类实现）
  Future<bool> loadCurrentPackageData(
    UserConfigProvider userConfigProvider,
  ) async {
    Log.i('DownloadBaseProvider._loadCurrentPackageData: 子类需要实现此方法');
    // 子类可以重写此方法来实现特定的逻辑
    return true;
  }

  // 去请求服务器获取可用包
  Future<bool> fetchAvailablePackages() async {
    Log.i(
      'DownloadBaseProvider.fetchAvailablePackages: 开始获取服务器上的 $verifyTag 包',
    );

    try {
      final url = '${AppConfig.instance.urlServer}$apiEndpointGetPacket';
      Log.i('DownloadBaseProvider.fetchAvailablePackages: 请求URL: $url');

      final response = await http
          .get(Uri.parse(url), headers: {'Content-Type': 'application/json'})
          .timeout(Duration(seconds: 30));

      Log.i(
        'DownloadBaseProvider.fetchAvailablePackages: HTTP状态码: ${response.statusCode}',
      );

      if (response.statusCode == 200) {
        final jsonMap = json.decode(response.body);
        Log.i(
          'DownloadBaseProvider.fetchAvailablePackages: 服务器响应: ${jsonMap.toString().length > 200 ? jsonMap.toString().substring(0, 200) + "..." : jsonMap.toString()}',
        );

        if (jsonMap['success'] == true) {
          List<dynamic> list = jsonMap['data'];
          Log.i(
            'DownloadBaseProvider.fetchAvailablePackages: 服务器返回 ${list.length} 个 $verifyTag 包',
          );

          //根据返回的内容获取服务端返回的多语言
          List<T> serverPackages = [];
          for (var pack in list) {
            try {
              T serverPack = createPackageFromJson(pack);
              serverPackages.add(serverPack);
            } catch (e, st) {
              Log.e(
                'DownloadBaseProvider.fetchAvailablePackages: 创建服务器包失败',
                error: e,
                stackTrace: st,
              );
            }
          }

          //清理需要上传的版本
          _downloadedPackages.clear();
          //遍历服务器返回的多语言版本，判断要不要更新
          for (T serverPack in serverPackages) {
            T? localPack = _supportedPackages
                .where((pack) => pack.code == serverPack.code)
                .firstOrNull;

            if (localPack == null) {
              // 本地没有这个包，可以下载
              Log.i(
                'DownloadBaseProvider.fetchAvailablePackages: 新包可下载: ${serverPack.code}',
              );
              //需要更新（是新的语言，本地没有）
              _downloadedPackages.add(serverPack);
            } else {
              // 本地有这个包，检查是否有更新
              int comparison = DownloadBasePack.compareVersions(
                serverPack.version,
                localPack.version!,
              );

              Log.i(
                'DownloadBaseProvider.fetchAvailablePackages: 版本比较 ${serverPack.code}: 服务器v${serverPack.version} vs 本地v${localPack.localVersion} = $comparison',
              );

              if (comparison > 0) {
                // 服务器版本更新，可以更新，有本地版本记录本地版本编号然后企业选在
                serverPack.updateLocalVersion(localPack.version);
                _downloadedPackages.add(serverPack);
              } else {
                Log.i(
                  'DownloadBaseProvider.fetchAvailablePackages: 包已是最新版本: ${serverPack.code}',
                );
              }
            }
          }

          Log.i(
            'DownloadBaseProvider.fetchAvailablePackages: 最终可用包数量: ${_downloadedPackages.length}',
          );
          notifyListeners();
          return true;
        } else {
          Log.w("DownloadBaseProvider.fetchAvailablePackages: 服务器返回失败响应");
        }
      } else {
        Log.w(
          "DownloadBaseProvider.fetchAvailablePackages: HTTP请求失败，状态码: ${response.statusCode}",
        );
      }
      return false;
    } catch (e, st) {
      Log.e(
        "DownloadBaseProvider.fetchAvailablePackages: 请求异常",
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  // 下载包
  Future<bool> downloadPackage(T package) async {
    Log.i(
      'DownloadBaseProvider.downloadPackage: 开始下载 $verifyTag 包: ${package.code}',
    );

    try {
      // 检查存储权限
      bool hasPermission = await _requestStoragePermission();
      if (!hasPermission) {
        Log.e('DownloadBaseProvider.downloadPackage: 存储权限被拒绝');
        throw Exception('存储权限被拒绝');
      }

      final url =
          '${AppConfig.instance.urlServer}$apiEndpointDownloadPacket/${package.uId}';
      Log.i('DownloadBaseProvider.downloadPackage: 下载URL: $url');

      final response = await http
          .get(Uri.parse(url), headers: {'Content-Type': 'application/json'})
          .timeout(Duration(seconds: 60));

      Log.i(
        'DownloadBaseProvider.downloadPackage: 下载响应状态: ${response.statusCode}',
      );

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);

        if (responseData == null) {
          Log.e('DownloadBaseProvider.downloadPackage: 响应数据为null');
          throw Exception('文件内容错误');
        }

        // 验证下载的文件类型
        final curVerifyTag = responseData['VerifyTag'] as String?;
        if (curVerifyTag != verifyTag) {
          Log.e(
            'DownloadBaseProvider.downloadPackage: 文件类型不匹配，期望: $verifyTag，实际: $curVerifyTag',
          );
          throw Exception('下载的文件类型不匹配');
        }

        final directory = await getPackagesDirectory();
        final file = File('${directory.path}/${package.code}.json');

        await file.writeAsString(response.body);
        Log.i('DownloadBaseProvider.downloadPackage: 文件保存到: ${file.path}');

        // 重新加载支持的包
        await loadSupportedPackages();

        // 从可用包列表中移除已下载的包
        _availablePackages.removeWhere((pack) => pack.code == package.code);

        notifyListeners();

        Log.i(
          'DownloadBaseProvider.downloadPackage: 成功下载 $verifyTag 包: ${package.code}',
        );
        return true;
      } else {
        Log.e(
          'DownloadBaseProvider.downloadPackage: HTTP下载失败，状态码: ${response.statusCode}',
        );
      }
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider.downloadPackage: 下载异常',
        error: e,
        stackTrace: st,
      );
    }

    Log.w('DownloadBaseProvider.downloadPackage: 下载失败: ${package.code}');
    return false;
  }

  // 删除下载的包
  Future<bool> deletePackage(String packageCode) async {
    Log.i(
      'DownloadBaseProvider.deletePackage: 开始删除 $verifyTag 包: $packageCode',
    );

    try {
      final directory = await getPackagesDirectory();
      final file = File('${directory.path}/$packageCode.json');

      if (await file.exists()) {
        await file.delete();
        Log.i('DownloadBaseProvider.deletePackage: 成功删除文件: ${file.path}');

        // 重新加载支持的包
        await loadSupportedPackages();
        notifyListeners();

        return true;
      } else {
        Log.w('DownloadBaseProvider.deletePackage: 文件不存在: ${file.path}');
        return false;
      }
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider.deletePackage: 删除包失败',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  // 检查包是否存在
  Future<bool> isPackageDownloaded(String packageCode) async {
    try {
      final directory = await getPackagesDirectory();
      final file = File('${directory.path}/$packageCode.json');
      return await file.exists();
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider.isPackageDownloaded: 检查包是否下载失败',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  // 获取包信息
  T? getPackageInfo(String packageCode) {
    try {
      return _supportedPackages
          .where((pack) => pack.code == packageCode)
          .firstOrNull;
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider.getPackageInfo: 获取包信息失败',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  // 清理缓存
  Future<void> clearCache() async {
    Log.i('DownloadBaseProvider.clearCache: 开始清理 $verifyTag 缓存');

    try {
      _availablePackages.clear();
      _downloadedPackages.clear();

      notifyListeners();

      Log.i('DownloadBaseProvider.clearCache: 缓存清理完成');
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider.clearCache: 清理缓存失败',
        error: e,
        stackTrace: st,
      );
    }
  }

  // 切换包
  Future<bool> changePackage(
    String packageCode,
    UserConfigProvider userConfigProvider,
  ) async {
    if (getLanguageCode(userConfigProvider) == packageCode) return true;
    if (!isPackageSupported(packageCode)) {
      Log.w('DownloadBaseProvider.changePackage: 语言包 $packageCode 不受支持');
      return false;
    }
    //设置当前语言保存
    await setCurrentLanguageCode(packageCode, userConfigProvider);
    //重新加载当前语言包
    await loadCurrentPackageData(userConfigProvider);

    notifyListeners();

    return true;
  }

  // 刷新包列表
  Future<void> refreshPackages() async {
    await loadSupportedPackages();
    notifyListeners();
  }

  bool isPackageSupported(String packageCode) {
    try {
      var vFind = _supportedPackages
          .where((curPack) => curPack.code == packageCode)
          .firstOrNull;
      return vFind != null;
    } catch (e, st) {
      Log.e(
        'DownloadBaseProvider.isPackageSupported: 检查包是否支持失败',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  @override
  void dispose() {
    Log.i('DownloadBaseProvider.dispose: 释放 $verifyTag 提供者资源');
    super.dispose();
  }
}
