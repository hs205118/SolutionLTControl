import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import '../../../../data/repositories/settings_repository_impl.dart';
import '../../../../data/repositories/settings_config.dart';

// 升级状态枚举
enum UpgradeStatus {
  checking, // 检查中
  available, // 有更新
  downloading, // 下载中
  completed, // 完成
  failed, // 失败
  latest, // 已是最新
}

class ConfigUpgradePage extends StatefulWidget {
  final SettingsRepositoryImpl settingsRepository;

  const ConfigUpgradePage({Key? key, required this.settingsRepository})
    : super(key: key);

  @override
  State<ConfigUpgradePage> createState() => _ConfigUpgradePageState();
}

class _ConfigUpgradePageState extends State<ConfigUpgradePage> {
  UpgradeStatus _status = UpgradeStatus.checking;
  double _downloadProgress = 0.0;
  String _statusMessage = '';
  String? _currentVersion;
  String? _latestVersion;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkForUpdates();
  }

  // 获取服务器URL
  Future<String?> _getServerUrl() async {
    try {
      return AppConfig.instance.urlServer;
    } catch (e) {
      return null;
    }
  }

  // 检查更新
  Future<void> _checkForUpdates() async {
    setState(() {
      _status = UpgradeStatus.checking;
      _statusMessage = '正在检查配置文件版本...';
      _errorMessage = null;
    });

    try {
      // 获取当前版本
      final currentConfig = widget.settingsRepository.currentConfig;
      _currentVersion = currentConfig.version ?? '0.0.0';

      // 获取服务器URL
      final serverUrl = await _getServerUrl();
      if (serverUrl == null) {
        throw Exception('未设置服务器地址，请先在设置中配置服务器URL');
      }

      // 构建版本检查URL
      final versionUrl =
          '${serverUrl..replaceAll(RegExp(r'/+$'), '')}/api/settingConfig/version';
      print("request:" + versionUrl);
      // 请求服务器版本信息
      final response = await http
          .get(
            Uri.parse(versionUrl),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final versionData = json.decode(response.body) as Map<String, dynamic>;
        if (versionData['success'] == false) {
          throw Exception('服务器返回失败');
        }
        _latestVersion = versionData['version'] as String?;

        if (_latestVersion == null) {
          throw Exception('服务器返回的版本信息格式错误');
        }

        // 比较版本
        if (_compareVersions(_currentVersion!, _latestVersion!) < 0) {
          setState(() {
            _status = UpgradeStatus.available;
            _statusMessage = '发现新版本配置文件';
          });
        } else {
          setState(() {
            _status = UpgradeStatus.latest;
            _statusMessage = '配置文件已是最新版本';
          });
        }
      } else {
        throw Exception('无法获取版本信息: ${response.statusCode}');
      }
    } catch (e) {
      setState(() {
        _status = UpgradeStatus.failed;
        _statusMessage = '检查更新失败';
        _errorMessage = e.toString();
      });
    }
  }

  // 版本比较函数
  int _compareVersions(String version1, String version2) {
    List<int> v1Parts = version1.split('.').map(int.parse).toList();
    List<int> v2Parts = version2.split('.').map(int.parse).toList();

    // 补齐版本号位数
    while (v1Parts.length < v2Parts.length) v1Parts.add(0);
    while (v2Parts.length < v1Parts.length) v2Parts.add(0);

    for (int i = 0; i < v1Parts.length; i++) {
      if (v1Parts[i] < v2Parts[i]) return -1;
      if (v1Parts[i] > v2Parts[i]) return 1;
    }
    return 0;
  }

  // 下载配置文件
  Future<void> _downloadConfig() async {
    setState(() {
      _status = UpgradeStatus.downloading;
      _statusMessage = '正在下载配置文件...';
      _downloadProgress = 0.0;
      _errorMessage = null;
    });

    try {
      final serverUrl = await _getServerUrl();
      final configUrl =
          '${serverUrl!..replaceAll(RegExp(r'/+$'), '')}/api/settingConfig/download';

      final request = http.Request('GET', Uri.parse(configUrl));
      final streamedResponse = await request.send();

      if (streamedResponse.statusCode != 200) {
        throw Exception('下载失败: ${streamedResponse.statusCode}');
      }

      final contentLength = streamedResponse.contentLength ?? 0;
      final List<int> bytes = [];
      int downloaded = 0;

      await for (final chunk in streamedResponse.stream) {
        bytes.addAll(chunk);
        downloaded += chunk.length;

        if (contentLength > 0) {
          setState(() {
            _downloadProgress = downloaded / contentLength;
          });
        }
      }

      // 解析下载的配置
      final configStr = utf8.decode(bytes);
      final configJson = json.decode(configStr) as Map<String, dynamic>;
      final newConfig = SettingsConfig.fromJson(configJson);

      // 保存新配置
      await widget.settingsRepository.saveConfig(newConfig);

      setState(() {
        _status = UpgradeStatus.completed;
        _statusMessage = '配置文件升级完成';
        _currentVersion = newConfig.version;
        _downloadProgress = 1.0;
      });
    } catch (e) {
      setState(() {
        _status = UpgradeStatus.failed;
        _statusMessage = '下载配置文件失败';
        _errorMessage = e.toString();
      });
    }
  }

  // 状态图标
  Widget _buildStatusIcon() {
    switch (_status) {
      case UpgradeStatus.checking:
        return const CircularProgressIndicator();
      case UpgradeStatus.available:
        return const Icon(Icons.system_update, size: 64, color: Colors.orange);
      case UpgradeStatus.downloading:
        return Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(
                value: _downloadProgress,
                strokeWidth: 4,
              ),
            ),
            Text(
              '${(_downloadProgress * 100).toInt()}%',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ],
        );
      case UpgradeStatus.completed:
        return const Icon(Icons.check_circle, size: 64, color: Colors.green);
      case UpgradeStatus.failed:
        return const Icon(Icons.error, size: 64, color: Colors.red);
      case UpgradeStatus.latest:
        return const Icon(
          Icons.check_circle_outline,
          size: 64,
          color: Colors.blue,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('配置文件升级'), elevation: 0),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildStatusIcon(),
                    const SizedBox(height: 24),
                    Text(
                      _statusMessage,
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    if (_currentVersion != null) ...[
                      _buildVersionInfo('当前版本', _currentVersion!),
                      const SizedBox(height: 8),
                    ],
                    if (_latestVersion != null) ...[
                      _buildVersionInfo('最新版本', _latestVersion!),
                      const SizedBox(height: 16),
                    ],
                    if (_status == UpgradeStatus.downloading) ...[
                      LinearProgressIndicator(
                        value: _downloadProgress,
                        backgroundColor: Colors.grey[300],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${(_downloadProgress * 100).toInt()}% 已完成',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red[50],
                          border: Border.all(color: Colors.red[300]!),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(color: Colors.red[700]),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _buildActionButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildVersionInfo(String label, String version) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('$label: ', style: Theme.of(context).textTheme.bodyMedium),
        Text(
          version,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).primaryColor,
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        if (_status == UpgradeStatus.available) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _downloadConfig,
              child: const Text('立即升级'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_status == UpgradeStatus.failed) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _checkForUpdates,
              child: const Text('重新检查'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_status == UpgradeStatus.completed) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('完成'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: (_status == UpgradeStatus.downloading)
                ? null
                : () => Navigator.of(context).pop(),
            child: const Text('返回'),
          ),
        ),
      ],
    );
  }
}

// 扩展SettingsConfig类（假设你需要添加version字段）
// class SettingsConfig {
//   final String? version;
//   final List<Device> deviceList;
//   
//   SettingsConfig({
//     this.version,
//     required this.deviceList,
//   });
//   
//   factory SettingsConfig.fromJson(Map<String, dynamic> json) {
//     return SettingsConfig(
//       version: json['version'] as String?,
//       deviceList: (json['deviceList'] as List?)
//           ?.map((e) => Device.fromJson(e as Map<String, dynamic>))
//           .toList() ?? [],
//     );
//   }
//   
//   Map<String, dynamic> toJson() {
//     return {
//       'version': version,
//       'deviceList': deviceList.map((e) => e.toJson()).toList(),
//     };
//   }
// }

// 使用示例：
// void navigateToUpgradePage(BuildContext context, SettingsRepositoryImpl repository) {
//   Navigator.of(context).push(
//     MaterialPageRoute(
//       builder: (context) => ConfigUpgradePage(settingsRepository: repository),
//     ),
//   ).then((result) {
//     if (result == true) {
//       // 升级完成，可以在这里做一些后续操作
//       print('配置文件升级完成');
//     }
//   });
// }