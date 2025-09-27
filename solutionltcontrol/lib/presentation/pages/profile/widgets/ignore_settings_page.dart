// ignore_settings_page.dart - 忽略设置页面
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/config/download_base_pack.dart';
import '../../../../data/repositories/ignore_config.dart';
import '../../../../config/config_storage.dart';
import 'package:provider/provider.dart';

class IgnoreSettingsPage extends StatefulWidget {
  const IgnoreSettingsPage({Key? key}) : super(key: key);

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConfigs();
    });
  }

  Future<void> _loadConfigs() async {
    final settingsRepository = context.read<ConfigProvider>();
    final savedConfigs = await ConfigStorage.loadIgnoreConfigs();
    final deviceList = settingsRepository.currentSettingsConfigData.deviceList;

    if (deviceList.isEmpty) {
      print('Warning: Device list is empty for Ignore Settings!');
      setState(() {
        ignoreConfigs.clear();
        _disposeControllers();
      });
      return;
    }

    _disposeControllers(); // 在重新加载前，先清空并释放旧的控制器

    setState(() {
      ignoreConfigs = deviceList.map((device) {
        deviceNames[device.deviceCode] = device.deviceName;

        final savedConfig = savedConfigs.firstWhere(
          (config) => config.deviceCode == device.deviceCode,
          orElse: () => IgnoreConfig(
            deviceCode: device.deviceCode,
            enableMaxIgnore: false, // 默认不启用忽略大值
            maxValue: 0, // 可以从设备默认值初始化
            enableMinIgnore: false, // 默认不启用忽略小值
            minValue: 0, // 可以从设备默认值初始化
          ),
        );

        ignoreMaxValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.maxValue.toString(),
        );
        ignoreMinValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.minValue.toString(),
        );

        return savedConfig;
      }).toList();
    });
  }

  void _disposeControllers() {
    ignoreMaxValueControllers.values.forEach(
      (controller) => controller.dispose(),
    );
    ignoreMinValueControllers.values.forEach(
      (controller) => controller.dispose(),
    );
    ignoreMaxValueControllers.clear();
    ignoreMinValueControllers.clear();
  }

  // 修改为直接保存到内存，并立即触发持久化存储
  void _updateIgnoreConfigAndSave(int index, IgnoreConfig newConfig) {
    setState(() {
      ignoreConfigs[index] = newConfig;
    });
    _saveCurrentConfigs(); // 立即保存
  }

  // 提取保存逻辑，每次配置改变时调用
  Future<void> _saveCurrentConfigs() async {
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

    await ConfigStorage.saveIgnoreConfigs(ignoreConfigs);
    // 自动保存无需显示SnackBar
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

  @override
  Widget build(BuildContext context) {
    final settingsRepository = context.watch<ConfigProvider>();
    final deviceList = settingsRepository.currentSettingsConfigData.deviceList;

    return Scaffold(
      body: deviceList.isEmpty
          ? _buildEmptyState()
          : ignoreConfigs.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Scrollbar(
              controller: _verticalScrollController, // 纵向滚动条
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _verticalScrollController,
                child: Scrollbar(
                  controller: _horizontalScrollController, // 横向滚动条
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalScrollController,
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: MediaQuery.of(context).size.width,
                      ),
                      child: DataTable(
                        columnSpacing: 12,
                        dataRowMinHeight: 60,
                        dataRowMaxHeight: 80,
                        headingRowColor:
                            MaterialStateProperty.resolveWith<Color?>((
                              Set<MaterialState> states,
                            ) {
                              if (states.contains(MaterialState.hovered)) {
                                return Theme.of(
                                  context,
                                ).colorScheme.primary.withOpacity(0.08);
                              }
                              return Theme.of(
                                context,
                              ).colorScheme.primary.withOpacity(0.1);
                            }),
                        columns: const [
                          DataColumn(
                            label: Text(
                              '设备名称',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '启用忽略大值',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '忽略大值',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '启用忽略小值',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '忽略小值',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                        rows: List<DataRow>.generate(ignoreConfigs.length, (
                          index,
                        ) {
                          final config = ignoreConfigs[index];
                          final deviceCode = config.deviceCode;

                          // 确保控制器已存在且文本与当前配置值同步
                          if (!ignoreMaxValueControllers.containsKey(
                            deviceCode,
                          )) {
                            ignoreMaxValueControllers[deviceCode] =
                                TextEditingController(
                                  text: config.maxValue.toString(),
                                );
                          } else if (ignoreMaxValueControllers[deviceCode]!
                                      .text !=
                                  config.maxValue.toString() &&
                              !ignoreMaxValueControllers[deviceCode]!
                                  .hasListeners) {
                            ignoreMaxValueControllers[deviceCode]!.text = config
                                .maxValue
                                .toString();
                          }

                          if (!ignoreMinValueControllers.containsKey(
                            deviceCode,
                          )) {
                            ignoreMinValueControllers[deviceCode] =
                                TextEditingController(
                                  text: config.minValue.toString(),
                                );
                          } else if (ignoreMinValueControllers[deviceCode]!
                                      .text !=
                                  config.minValue.toString() &&
                              !ignoreMinValueControllers[deviceCode]!
                                  .hasListeners) {
                            ignoreMinValueControllers[deviceCode]!.text = config
                                .minValue
                                .toString();
                          }

                          return DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  deviceNames[deviceCode] ?? '未知设备',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              // 启用忽略大值开关
                              DataCell(
                                Switch(
                                  value: config.enableMaxIgnore,
                                  onChanged: (value) {
                                    final updatedConfig = config.copyWith(
                                      enableMaxIgnore: value,
                                    );
                                    _updateIgnoreConfigAndSave(
                                      index,
                                      updatedConfig,
                                    ); // 更改后立即保存
                                  },
                                ),
                              ),
                              // 忽略大值
                              DataCell(
                                config.enableMaxIgnore
                                    ? SizedBox(
                                        width: 80,
                                        child: TextField(
                                          controller:
                                              ignoreMaxValueControllers[deviceCode],
                                          decoration: const InputDecoration(
                                            border: OutlineInputBorder(),
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 8,
                                                ),
                                          ),
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                                signed: true,
                                              ),
                                          onChanged: (value) {
                                            final doubleValue =
                                                double.tryParse(value) ??
                                                config.maxValue;
                                            final updatedConfig = config
                                                .copyWith(
                                                  maxValue: doubleValue,
                                                );
                                            _updateIgnoreConfigAndSave(
                                              index,
                                              updatedConfig,
                                            );
                                          },
                                        ),
                                      )
                                    : const Text('-'),
                              ),
                              // 启用忽略小值开关
                              DataCell(
                                Switch(
                                  value: config.enableMinIgnore,
                                  onChanged: (value) {
                                    final updatedConfig = config.copyWith(
                                      enableMinIgnore: value,
                                    );
                                    _updateIgnoreConfigAndSave(
                                      index,
                                      updatedConfig,
                                    ); // 更改后立即保存
                                  },
                                ),
                              ),
                              // 忽略小值
                              DataCell(
                                config.enableMinIgnore
                                    ? SizedBox(
                                        width: 80,
                                        child: TextField(
                                          controller:
                                              ignoreMinValueControllers[deviceCode],
                                          decoration: const InputDecoration(
                                            border: OutlineInputBorder(),
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 8,
                                                ),
                                          ),
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                                signed: true,
                                              ),
                                          onChanged: (value) {
                                            final doubleValue =
                                                double.tryParse(value) ??
                                                config.minValue;
                                            final updatedConfig = config
                                                .copyWith(
                                                  minValue: doubleValue,
                                                );
                                            _updateIgnoreConfigAndSave(
                                              index,
                                              updatedConfig,
                                            );
                                          },
                                        ),
                                      )
                                    : const Text('-'),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.warning, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text('没有找到设备数据', style: TextStyle(fontSize: 18, color: Colors.grey)),
          SizedBox(height: 8),
          Text('请确保设备列表已正确配置', style: TextStyle(color: Colors.grey)),
        ],
      ),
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
