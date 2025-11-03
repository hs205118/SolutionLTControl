import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import '../../../../data/repositories/alarm_config.dart';
import '../../../../config/config_storage_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import '../../../config/download_language_provider.dart';

class AlarmSettingsPage extends StatefulWidget {
  final MultiCommManager multi;

  const AlarmSettingsPage({super.key, required this.multi});

  @override
  State<AlarmSettingsPage> createState() => _AlarmSettingsPageState();
}

class _AlarmSettingsPageState extends State<AlarmSettingsPage> {
  List<AlarmConfig> alarmConfigs = [];
  final Map<int, TextEditingController> maxValueControllers = {};
  final Map<int, TextEditingController> minValueControllers = {};
  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadConfigs();
  }

  // 安全的颜色解析方法
  Color _parseColor(String colorString) {
    try {
      if (colorString.isEmpty) {
        return Colors.red; // 默认颜色
      }

      String cleanColorString = colorString.replaceAll('#', '');
      if (cleanColorString.length == 6) {
        return Color(int.parse('0xff$cleanColorString'));
      } else if (cleanColorString.length == 8) {
        return Color(int.parse('0x$cleanColorString'));
      } else {
        return Colors.red; // 默认颜色
      }
    } catch (e) {
      return Colors.red; // 解析失败时返回默认颜色
    }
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

      final configStorageProvider = context.read<ConfigStorageProvider>();
      final settingsRepository = context.read<DownloadConfigProvider>();
      final deviceList =
          settingsRepository.currentSettingsConfigData.deviceList;
      final connectedDeviceCodes = _getConnectedDeviceCodes();

      if (connectedDeviceCodes.isEmpty) {
        setState(() {
          _isLoading = false;
          alarmConfigs = [];
        });
        return;
      }

      // 只保留已连接的设备配置
      final filteredDevices = deviceList
          .where((device) => connectedDeviceCodes.contains(device.deviceCode))
          .toList();

      final List<AlarmConfig> configs = [];

      // 清理旧的控制器
      _disposeControllers();

      for (final device in filteredDevices) {
        // 查找已保存的配置
        final savedConfig = configStorageProvider.listAlarmConfig.firstWhere(
          (config) => config.deviceCode == device.deviceCode,
          orElse: () => AlarmConfig(
            deviceCode: device.deviceCode,
            enableMaxAlarm: false,
            maxValue: 0,
            maxAlarmColor: '',
            enableMinAlarm: false,
            minValue: 0,
            minAlarmColor: '',
          ),
        );

        // 初始化控制器
        maxValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.maxValue.toString(),
        );
        minValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.minValue.toString(),
        );

        configs.add(savedConfig);
      }

      if (mounted) {
        setState(() {
          alarmConfigs = configs;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          final lang = context.read<DownloadLanguageProvider>();
          _errorMessage = '${lang.translate('alarm_config_load_failed')}: $e';
        });
      }
    }
  }

  void _disposeControllers() {
    for (var controller in maxValueControllers.values) {
      controller.dispose();
    }
    for (var controller in minValueControllers.values) {
      controller.dispose();
    }
    maxValueControllers.clear();
    minValueControllers.clear();
  }

  Future<void> _saveConfigs(ConfigStorageProvider configStorageProvider) async {
    try {
      await configStorageProvider.saveAlarmConfigs(alarmConfigs);
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.translate('alarm_config_saved')),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('alarm_config_save_failed_prefix')}: $e',
            ),
          ),
        );
      }
    }
  }

  void _updateAlarmConfig(
    ConfigStorageProvider configStorageProvider,
    int index,
    AlarmConfig newConfig,
  ) {
    if (index >= 0 && index < alarmConfigs.length) {
      setState(() {
        alarmConfigs[index] = newConfig;
      });
      _saveConfigs(configStorageProvider);
    }
  }

  Future<void> _showColorPicker(
    ConfigStorageProvider configStorageProvider,
    int index,
    bool isMaxAlarm,
  ) async {
    if (index >= alarmConfigs.length) return;

    final currentConfig = alarmConfigs[index];
    Color currentColor = _parseColor(
      isMaxAlarm ? currentConfig.maxAlarmColor : currentConfig.minAlarmColor,
    );
    final lang = context.read<DownloadLanguageProvider>();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          isMaxAlarm
              ? lang.translate('select_max_alarm_color')
              : lang.translate('select_min_alarm_color'),
        ),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: currentColor,
            onColorChanged: (color) {
              currentColor = color;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(lang.translate('cancel')),
          ),
          TextButton(
            onPressed: () {
              final colorString =
                  '#${currentColor.value.toRadixString(16).substring(2)}';
              final updatedConfig = AlarmConfig(
                deviceCode: currentConfig.deviceCode,
                enableMaxAlarm: currentConfig.enableMaxAlarm,
                maxValue: currentConfig.maxValue,
                maxAlarmColor: isMaxAlarm
                    ? colorString
                    : currentConfig.maxAlarmColor,
                enableMinAlarm: currentConfig.enableMinAlarm,
                minValue: currentConfig.minValue,
                minAlarmColor: isMaxAlarm
                    ? currentConfig.minAlarmColor
                    : colorString,
              );
              _updateAlarmConfig(configStorageProvider, index, updatedConfig);
              Navigator.pop(context);
            },
            child: Text(lang.translate('confirm')),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingWidget() {
    final lang = context.read<DownloadLanguageProvider>();
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(lang.translate('loading_configs')),
        ],
      ),
    );
  }

  Widget _buildErrorWidget() {
    final lang = context.read<DownloadLanguageProvider>();
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            lang.translate('load_failed'),
            style: TextStyle(fontSize: 18, color: Colors.red[700]),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage,
            style: const TextStyle(color: Colors.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadConfigs,
            child: Text(lang.translate('reload')),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyDeviceWidget() {
    final lang = context.read<DownloadLanguageProvider>();
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.device_hub_outlined, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          Text(
            lang.translate('no_connected_devices'),
            style: const TextStyle(fontSize: 18, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          Text(
            lang.translate('connect_devices_first'),
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceList(ConfigStorageProvider configStorageProvider) {
    final settingsConfig = context.watch<DownloadConfigProvider>();
    final deviceList = settingsConfig.currentSettingsConfigData.deviceList;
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
        itemCount: alarmConfigs.length,
        itemBuilder: (context, index) {
          if (index >= alarmConfigs.length || index >= filteredDevices.length) {
            return const SizedBox.shrink();
          }

          final config = alarmConfigs[index];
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
                      Builder(
                        builder: (context) {
                          final lang = context.read<DownloadLanguageProvider>();
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8.0,
                              vertical: 4.0,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green[100],
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              lang.translate('connected'),
                              style: TextStyle(
                                color: Colors.green[700],
                                fontSize: 12,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 最大预警设置
                  Row(
                    children: [
                      Builder(
                        builder: (context) {
                          final lang = context.read<DownloadLanguageProvider>();
                          return Text(lang.translate('enable_max_alarm'));
                        },
                      ),
                      const Spacer(),
                      Switch(
                        value: config.enableMaxAlarm,
                        onChanged: (value) {
                          final updatedConfig = AlarmConfig(
                            deviceCode: config.deviceCode,
                            enableMaxAlarm: value,
                            maxValue: config.maxValue,
                            maxAlarmColor: config.maxAlarmColor,
                            enableMinAlarm: config.enableMinAlarm,
                            minValue: config.minValue,
                            minAlarmColor: config.minAlarmColor,
                          );
                          _updateAlarmConfig(
                            configStorageProvider,
                            index,
                            updatedConfig,
                          );
                        },
                      ),
                    ],
                  ),

                  if (config.enableMaxAlarm) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Builder(
                            builder: (context) {
                              final lang = context
                                  .read<DownloadLanguageProvider>();
                              return TextField(
                                controller:
                                    maxValueControllers[config.deviceCode],
                                decoration: InputDecoration(
                                  labelText: lang.translate('max_value_label'),
                                  border: const OutlineInputBorder(),
                                ),
                                keyboardType: TextInputType.number,
                                onChanged: (value) {
                                  final doubleValue =
                                      double.tryParse(value) ?? config.maxValue;
                                  final updatedConfig = AlarmConfig(
                                    deviceCode: config.deviceCode,
                                    enableMaxAlarm: config.enableMaxAlarm,
                                    maxValue: doubleValue,
                                    maxAlarmColor: config.maxAlarmColor,
                                    enableMinAlarm: config.enableMinAlarm,
                                    minValue: config.minValue,
                                    minAlarmColor: config.minAlarmColor,
                                  );
                                  _updateAlarmConfig(
                                    configStorageProvider,
                                    index,
                                    updatedConfig,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 1,
                          child: GestureDetector(
                            onTap: () => _showColorPicker(
                              configStorageProvider,
                              index,
                              true,
                            ),
                            child: Builder(
                              builder: (context) {
                                final lang = context
                                    .read<DownloadLanguageProvider>();
                                return Container(
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: _parseColor(config.maxAlarmColor),
                                    border: Border.all(color: Colors.grey),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Center(
                                    child: Text(
                                      lang.translate('alarm_color'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),

                  // 最小预警设置
                  Row(
                    children: [
                      Builder(
                        builder: (context) {
                          final lang = context.read<DownloadLanguageProvider>();
                          return Text(lang.translate('enable_min_alarm'));
                        },
                      ),
                      const Spacer(),
                      Switch(
                        value: config.enableMinAlarm,
                        onChanged: (value) {
                          final updatedConfig = AlarmConfig(
                            deviceCode: config.deviceCode,
                            enableMaxAlarm: config.enableMaxAlarm,
                            maxValue: config.maxValue,
                            maxAlarmColor: config.maxAlarmColor,
                            enableMinAlarm: value,
                            minValue: config.minValue,
                            minAlarmColor: config.minAlarmColor,
                          );
                          _updateAlarmConfig(
                            configStorageProvider,
                            index,
                            updatedConfig,
                          );
                        },
                      ),
                    ],
                  ),

                  if (config.enableMinAlarm) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Builder(
                            builder: (context) {
                              final lang = context
                                  .read<DownloadLanguageProvider>();
                              return TextField(
                                controller:
                                    minValueControllers[config.deviceCode],
                                decoration: InputDecoration(
                                  labelText: lang.translate('min_value_label'),
                                  border: const OutlineInputBorder(),
                                ),
                                keyboardType: TextInputType.number,
                                onChanged: (value) {
                                  final doubleValue =
                                      double.tryParse(value) ?? config.minValue;
                                  final updatedConfig = AlarmConfig(
                                    deviceCode: config.deviceCode,
                                    enableMaxAlarm: config.enableMaxAlarm,
                                    maxValue: config.maxValue,
                                    maxAlarmColor: config.maxAlarmColor,
                                    enableMinAlarm: config.enableMinAlarm,
                                    minValue: doubleValue,
                                    minAlarmColor: config.minAlarmColor,
                                  );
                                  _updateAlarmConfig(
                                    configStorageProvider,
                                    index,
                                    updatedConfig,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 1,
                          child: GestureDetector(
                            onTap: () => _showColorPicker(
                              configStorageProvider,
                              index,
                              false,
                            ),
                            child: Builder(
                              builder: (context) {
                                final lang = context
                                    .read<DownloadLanguageProvider>();
                                return Container(
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: _parseColor(config.minAlarmColor),
                                    border: Border.all(color: Colors.grey),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Center(
                                    child: Text(
                                      lang.translate('alarm_color'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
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
        // title: const Text('报警设置'),
        title: const SizedBox.shrink(), // 不显示标题
        // 可选：左对齐，减少中间占位
        centerTitle: false,
        //不显示返回按钮
        automaticallyImplyLeading: false,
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
    super.dispose();
  }
}
