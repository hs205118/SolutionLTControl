// ignore_settings_page.dart - 忽略设置页面
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import '../../../../data/repositories/ignore_config.dart';
import '../../../../config/config_storage_provider.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

class IgnoreSettingsPage extends StatefulWidget {
  final MultiCommManager multi;

  const IgnoreSettingsPage({super.key, required this.multi});

  @override
  State<IgnoreSettingsPage> createState() => _IgnoreSettingsPageState();
}

class _IgnoreSettingsPageState extends State<IgnoreSettingsPage> {
  List<IgnoreConfig> ignoreConfigs = [];
  final Map<int, String> deviceNames = {}; // 存储设备名称，用于显示
  final Map<int, TextEditingController> ignoreMaxValueControllers = {};
  final Map<int, TextEditingController> ignoreMinValueControllers = {};

  final ScrollController _horizontalScrollController = ScrollController();
  final ScrollController _verticalScrollController = ScrollController();

  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadConfigs();
  }

  // 获取已连接设备的代码列表
  List<int> _getConnectedDeviceCodes() {
    try {
      return widget.multi.managers
          .map((manager) => manager.getConfigDeviceCode())
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> _loadConfigs() async {
    try {
      setState(() {
        _isLoading = true;
        _hasError = false;
      });

      final settingsRepository = context.read<ConfigProvider>();

      final configStorageProvider = context.read<ConfigStorageProvider>();
      final deviceList =
          settingsRepository.currentSettingsConfigData.deviceList;
      final connectedDeviceCodes = _getConnectedDeviceCodes();

      if (connectedDeviceCodes.isEmpty) {
        setState(() {
          _isLoading = false;
          ignoreConfigs = [];
          deviceNames.clear();
        });
        return;
      }

      // 只保留已连接的设备配置
      final filteredDevices = deviceList
          .where((device) => connectedDeviceCodes.contains(device.deviceCode))
          .toList();

      // 清理旧的控制器
      _disposeControllers();
      deviceNames.clear();

      final List<IgnoreConfig> configs = [];

      for (final device in filteredDevices) {
        deviceNames[device.deviceCode] = device.deviceName;

        // 查找已保存的配置
        final savedConfig = configStorageProvider.listIgnoreConfig.firstWhere(
          (config) => config.deviceCode == device.deviceCode,
          orElse: () => IgnoreConfig(
            deviceCode: device.deviceCode,
            enableMaxIgnore: false, // 默认不启用忽略大值
            maxValue: 0, // 可以从设备默认值初始化
            enableMinIgnore: false, // 默认不启用忽略小值
            minValue: 0, // 可以从设备默认值初始化
          ),
        );

        // 初始化控制器
        ignoreMaxValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.maxValue.toString(),
        );
        ignoreMinValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.minValue.toString(),
        );

        configs.add(savedConfig);
      }

      if (mounted) {
        setState(() {
          ignoreConfigs = configs;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = '加载配置失败: $e';
        });
      }
    }
  }

  void _disposeControllers() {
    for (var controller in ignoreMaxValueControllers.values) {
      controller.dispose();
    }
    for (var controller in ignoreMinValueControllers.values) {
      controller.dispose();
    }
    ignoreMaxValueControllers.clear();
    ignoreMinValueControllers.clear();
  }

  // 修改为直接保存到内存，并立即触发持久化存储
  void _updateIgnoreConfigAndSave(
    ConfigStorageProvider configStorageProvider,
    int index,
    IgnoreConfig newConfig,
  ) {
    if (index >= 0 && index < ignoreConfigs.length) {
      setState(() {
        ignoreConfigs[index] = newConfig;
      });
      _saveCurrentConfigs(configStorageProvider); // 立即保存
    }
  }

  // 提取保存逻辑，每次配置改变时调用
  Future<void> _saveCurrentConfigs(
    ConfigStorageProvider configStorageProvider,
  ) async {
    try {
      final List<IgnoreConfig> updatedIgnoreConfigs = [];
      for (int i = 0; i < ignoreConfigs.length; i++) {
        IgnoreConfig currentConfig = ignoreConfigs[i];
        final deviceCode = currentConfig.deviceCode;

        final String? maxText = ignoreMaxValueControllers[deviceCode]?.text;
        final double? parsedMaxValue = double.tryParse(maxText ?? '');
        if (parsedMaxValue != null) {
          currentConfig = currentConfig.copyWith(maxValue: parsedMaxValue);
        } else if (maxText != null && maxText.isNotEmpty) {
          print(
            'Warning: Invalid ignore max value for device $deviceCode: $maxText',
          );
        }

        final String? minText = ignoreMinValueControllers[deviceCode]?.text;
        final double? parsedMinValue = double.tryParse(minText ?? '');
        if (parsedMinValue != null) {
          currentConfig = currentConfig.copyWith(minValue: parsedMinValue);
        } else if (minText != null && minText.isNotEmpty) {
          print(
            'Warning: Invalid ignore min value for device $deviceCode: $minText',
          );
        }
        updatedIgnoreConfigs.add(currentConfig);
      }

      if (!listEquals(ignoreConfigs, updatedIgnoreConfigs)) {
        // 避免不必要的setState
        setState(() {
          ignoreConfigs = updatedIgnoreConfigs;
        });
      }

      await configStorageProvider.saveIgnoreConfigs(ignoreConfigs);
      // 自动保存无需显示SnackBar
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('保存失败: $e')));
      }
    }
  }

  // 辅助函数，比较两个IgnoreConfig列表是否相同
  bool listEquals(List<IgnoreConfig> a, List<IgnoreConfig> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].deviceCode != b[i].deviceCode ||
          a[i].enableMaxIgnore != b[i].enableMaxIgnore ||
          a[i].maxValue != b[i].maxValue ||
          a[i].enableMinIgnore != b[i].enableMinIgnore ||
          a[i].minValue != b[i].minValue) {
        return false;
      }
    }
    return true;
  }

  Widget _buildLoadingWidget() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('加载配置中...'),
        ],
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text('加载失败', style: TextStyle(fontSize: 18, color: Colors.red[700])),
          const SizedBox(height: 8),
          Text(
            _errorMessage,
            style: const TextStyle(color: Colors.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _loadConfigs, child: const Text('重新加载')),
        ],
      ),
    );
  }

  Widget _buildEmptyDeviceWidget() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.device_hub_outlined, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text('没有已连接设备', style: TextStyle(fontSize: 18, color: Colors.grey)),
          SizedBox(height: 8),
          Text('请连接设备后再配置', style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildDeviceList(ConfigStorageProvider configStorageProvider) {
    final settingsRepository = context.watch<ConfigProvider>();
    final deviceList = settingsRepository.currentSettingsConfigData.deviceList;
    final connectedDeviceCodes = _getConnectedDeviceCodes();

    // 过滤出已连接的设备
    final filteredDevices = deviceList
        .where((device) => connectedDeviceCodes.contains(device.deviceCode))
        .toList();

    if (filteredDevices.isEmpty) {
      return _buildEmptyDeviceWidget();
    }

    return RefreshIndicator(
      onRefresh: _loadConfigs,
      child: ListView.builder(
        itemCount: ignoreConfigs.length,
        itemBuilder: (context, index) {
          if (index >= ignoreConfigs.length ||
              index >= filteredDevices.length) {
            return const SizedBox.shrink();
          }

          final config = ignoreConfigs[index];
          final device = filteredDevices[index];

          return Card(
            margin: const EdgeInsets.all(8.0),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        device.deviceName,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8.0,
                          vertical: 4.0,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green[100],
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '已连接',
                          style: TextStyle(
                            color: Colors.green[700],
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 最大忽略设置
                  Row(
                    children: [
                      const Text('启用忽略大值'),
                      const Spacer(),
                      Switch(
                        value: config.enableMaxIgnore,
                        onChanged: (value) {
                          final updatedConfig = config.copyWith(
                            enableMaxIgnore: value,
                          );
                          _updateIgnoreConfigAndSave(
                            configStorageProvider,
                            index,
                            updatedConfig,
                          );
                        },
                      ),
                    ],
                  ),

                  if (config.enableMaxIgnore) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller:
                                ignoreMaxValueControllers[config.deviceCode],
                            decoration: const InputDecoration(
                              labelText: '忽略大值',
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            onChanged: (value) {
                              final doubleValue =
                                  double.tryParse(value) ?? config.maxValue;
                              final updatedConfig = config.copyWith(
                                maxValue: doubleValue,
                              );
                              _updateIgnoreConfigAndSave(
                                configStorageProvider,
                                index,
                                updatedConfig,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Expanded(
                          flex: 1,
                          child: SizedBox(), // 占位，保持布局一致性
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),

                  // 最小忽略设置
                  Row(
                    children: [
                      const Text('启用忽略小值'),
                      const Spacer(),
                      Switch(
                        value: config.enableMinIgnore,
                        onChanged: (value) {
                          final updatedConfig = config.copyWith(
                            enableMinIgnore: value,
                          );
                          _updateIgnoreConfigAndSave(
                            configStorageProvider,
                            index,
                            updatedConfig,
                          );
                        },
                      ),
                    ],
                  ),

                  if (config.enableMinIgnore) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller:
                                ignoreMinValueControllers[config.deviceCode],
                            decoration: const InputDecoration(
                              labelText: '忽略小值',
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            onChanged: (value) {
                              final doubleValue =
                                  double.tryParse(value) ?? config.minValue;
                              final updatedConfig = config.copyWith(
                                minValue: doubleValue,
                              );
                              _updateIgnoreConfigAndSave(
                                configStorageProvider,
                                index,
                                updatedConfig,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Expanded(
                          flex: 1,
                          child: SizedBox(), // 占位，保持布局一致性
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final configStorageProvider = context.read<ConfigStorageProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('忽略设置'),
        actions: [
          if (!_isLoading && ignoreConfigs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loadConfigs,
              tooltip: '刷新',
            ),
        ],
      ),
      body: _isLoading
          ? _buildLoadingWidget()
          : _hasError
          ? _buildErrorWidget()
          : _buildDeviceList(configStorageProvider),
    );
  }

  @override
  void dispose() {
    _disposeControllers();
    _horizontalScrollController.dispose();
    _verticalScrollController.dispose();
    super.dispose();
  }
}
