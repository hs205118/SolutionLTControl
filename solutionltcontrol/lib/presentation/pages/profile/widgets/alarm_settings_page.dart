import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import '../../../../data/repositories/alarm_config.dart';
import '../../../../config/config_storage.dart';
import '../../../../data/repositories/settings_repository_impl.dart';

class AlarmSettingsPage extends StatefulWidget {
  const AlarmSettingsPage({Key? key}) : super(key: key);

  @override
  State<AlarmSettingsPage> createState() => _AlarmSettingsPageState();
}

class _AlarmSettingsPageState extends State<AlarmSettingsPage> {
  List<AlarmConfig> alarmConfigs = [];
  final Map<int, String> deviceNames = {}; // 存储设备名称
  final Map<int, TextEditingController> maxValueControllers = {};
  final Map<int, TextEditingController> minValueControllers = {};

  // 用于控制横向滚动的Controller
  final ScrollController _horizontalScrollController = ScrollController();
  // 用于控制纵向滚动的Controller
  final ScrollController _verticalScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConfigs();
    });
  }

  Future<void> _loadConfigs() async {
    print("111=============================");
    final settingsRepository = context.read<SettingsRepositoryImpl>();
    print("222=============================");
    final savedConfigs = await ConfigStorage.loadAlarmConfigs();
    print("3333=============================");
    final deviceList = settingsRepository.currentConfig.deviceList;
    print("4444=============================");
    if (deviceList.isEmpty) {
      setState(() {
        alarmConfigs.clear();
        _disposeControllers(); // 清理所有控制器
      });
      return;
    }

    _disposeControllers(); // 在重新加载前，先清空并释放旧的控制器
    print("55555=============================");
    setState(() {
      alarmConfigs = deviceList.map((device) {
        deviceNames[device.deviceCode] = device.deviceName;

        final savedConfig = savedConfigs.firstWhere(
          (config) => config.deviceCode == device.deviceCode,
          orElse: () => AlarmConfig(
            deviceCode: device.deviceCode,
            enableMaxAlarm: device.enableMaxAlarm,
            maxValue: device.maxValue,
            maxAlarmColor: device.maxAlarmColor,
            enableMinAlarm: device.enableMinAlarm,
            minValue: device.minValue,
            minAlarmColor: device.minAlarmColor,
          ),
        );

        maxValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.maxValue.toString(),
        );
        minValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.minValue.toString(),
        );

        return savedConfig;
      }).toList();
    });
    print("666666=============================");
  }

  // 辅助方法，用于释放所有TextEditingController
  void _disposeControllers() {
    maxValueControllers.values.forEach((controller) => controller.dispose());
    minValueControllers.values.forEach((controller) => controller.dispose());
    maxValueControllers.clear();
    minValueControllers.clear();
  }

  // 修改为直接保存到内存，并立即触发持久化存储
  void _updateAlarmConfigAndSave(int index, AlarmConfig newConfig) {
    setState(() {
      alarmConfigs[index] = newConfig;
    });
    _saveCurrentConfigs(); // 立即保存
  }

  // 提取保存逻辑，每次配置改变时调用
  Future<void> _saveCurrentConfigs() async {
    // 遍历所有 alarmConfigs，从对应的 TextEditingController 中读取最新值
    final List<AlarmConfig> updatedAlarmConfigs = [];
    for (int i = 0; i < alarmConfigs.length; i++) {
      AlarmConfig currentConfig = alarmConfigs[i];
      final deviceCode = currentConfig.deviceCode;

      // 从控制器中读取最大预警值
      final String? maxText = maxValueControllers[deviceCode]?.text;
      final double? parsedMaxValue = double.tryParse(maxText ?? '');
      if (parsedMaxValue != null) {
        // 只有解析成功才更新
        currentConfig = currentConfig.copyWith(maxValue: parsedMaxValue);
      } else if (maxText != null && maxText.isNotEmpty) {
        // 如果输入了无效字符，不更新值，但可以给用户提示
        print('Warning: Invalid max value for device $deviceCode: $maxText');
        // 可选：显示SnackBar提示
        // ScaffoldMessenger.of(context).showSnackBar(
        //   SnackBar(content: Text('设备 ${deviceNames[deviceCode] ?? '未知'} 的最大预警值 "$maxText" 无效。')),
        // );
      }

      // 从控制器中读取最小预警值
      final String? minText = minValueControllers[deviceCode]?.text;
      final double? parsedMinValue = double.tryParse(minText ?? '');
      if (parsedMinValue != null) {
        // 只有解析成功才更新
        currentConfig = currentConfig.copyWith(minValue: parsedMinValue);
      } else if (minText != null && minText.isNotEmpty) {
        print('Warning: Invalid min value for device $deviceCode: $minText');
        // 可选：显示SnackBar提示
      }
      updatedAlarmConfigs.add(currentConfig);
    }

    // 更新内存中的 alarmConfigs (如果直接在_updateAlarmConfigAndSave中改了，这里可跳过setState)
    // 这里的setState是为了确保_saveCurrentConfigs作为独立函数被调用时也能更新UI
    if (!listEquals(alarmConfigs, updatedAlarmConfigs)) {
      // 避免不必要的setState
      setState(() {
        alarmConfigs = updatedAlarmConfigs;
      });
    }

    await ConfigStorage.saveAlarmConfigs(alarmConfigs);
    // 自动保存无需显示SnackBar，以免频繁打扰用户
    // if (mounted) {
    //   ScaffoldMessenger.of(context).showSnackBar(
    //     const SnackBar(content: Text('配置已自动保存')),
    //   );
    // }
  }

  // 辅助函数，比较两个AlarmConfig列表是否相同
  bool listEquals(List<AlarmConfig> a, List<AlarmConfig> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].deviceCode != b[i].deviceCode ||
          a[i].enableMaxAlarm != b[i].enableMaxAlarm ||
          a[i].maxValue != b[i].maxValue ||
          a[i].maxAlarmColor != b[i].maxAlarmColor ||
          a[i].enableMinAlarm != b[i].enableMinAlarm ||
          a[i].minValue != b[i].minValue ||
          a[i].minAlarmColor != b[i].minAlarmColor) {
        return false;
      }
    }
    return true;
  }

  Future<void> _showColorPicker(int index, bool isMaxAlarm) async {
    final currentConfig = alarmConfigs[index];
    Color initialColor;
    try {
      initialColor = Color(
        int.parse(
          (isMaxAlarm
                  ? currentConfig.maxAlarmColor
                  : currentConfig.minAlarmColor)
              .replaceAll('#', '0xff'),
        ),
      );
    } catch (e) {
      print('Error parsing color string: $e. Using default color.');
      initialColor = isMaxAlarm ? Colors.red : Colors.blue; // 解析失败时提供默认颜色
    }

    Color tempPickerColor = initialColor;

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isMaxAlarm ? '选择最大预警颜色' : '选择最小预警颜色'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: tempPickerColor,
            onColorChanged: (color) {
              tempPickerColor = color;
            },
            pickerAreaHeightPercent: 0.8,
            enableAlpha: false,
            displayThumbColor: true,
            paletteType: PaletteType.hsvWithHue,
            labelTypes: const [],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final colorString =
                  '#${tempPickerColor.value.toRadixString(16).substring(2).toUpperCase()}';

              final updatedConfig = currentConfig.copyWith(
                maxAlarmColor: isMaxAlarm ? colorString : null,
                minAlarmColor: isMaxAlarm ? null : colorString,
              );
              _updateAlarmConfigAndSave(index, updatedConfig); // 更改后立即保存
              Navigator.pop(context);
            },
            child: const Text('确定'),
          ),
        ],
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
  Widget build(BuildContext context) {
    final settingsRepository = context.watch<SettingsRepositoryImpl>();
    final deviceList = settingsRepository.currentConfig.deviceList;

    return Scaffold(
      body: deviceList.isEmpty
          ? _buildEmptyState()
          : alarmConfigs.isEmpty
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
                        // 确保表格至少占满屏幕宽度，如果内容更多则允许滚动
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
                              '启用最大预警',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '最大预警值',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '最大预警颜色',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '启用最小预警',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '最小预警值',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '最小预警颜色',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                        rows: List<DataRow>.generate(alarmConfigs.length, (
                          index,
                        ) {
                          final config = alarmConfigs[index];
                          final deviceCode = config.deviceCode;

                          // 确保控制器已存在且文本与当前配置值同步
                          if (!maxValueControllers.containsKey(deviceCode)) {
                            maxValueControllers[deviceCode] =
                                TextEditingController(
                                  text: config.maxValue.toString(),
                                );
                          } else if (maxValueControllers[deviceCode]!.text !=
                                  config.maxValue.toString() &&
                              !maxValueControllers[deviceCode]!.hasListeners) {
                            // 仅在控制器文本与配置不符且用户未编辑时更新
                            maxValueControllers[deviceCode]!.text = config
                                .maxValue
                                .toString();
                          }

                          if (!minValueControllers.containsKey(deviceCode)) {
                            minValueControllers[deviceCode] =
                                TextEditingController(
                                  text: config.minValue.toString(),
                                );
                          } else if (minValueControllers[deviceCode]!.text !=
                                  config.minValue.toString() &&
                              !minValueControllers[deviceCode]!.hasListeners) {
                            minValueControllers[deviceCode]!.text = config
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
                              // 最大预警启用开关
                              DataCell(
                                Switch(
                                  value: config.enableMaxAlarm,
                                  onChanged: (value) {
                                    final updatedConfig = config.copyWith(
                                      enableMaxAlarm: value,
                                    );
                                    _updateAlarmConfigAndSave(
                                      index,
                                      updatedConfig,
                                    ); // 更改后立即保存
                                  },
                                ),
                              ),
                              // 最大预警值
                              DataCell(
                                config.enableMaxAlarm
                                    ? SizedBox(
                                        width: 80,
                                        child: TextField(
                                          controller:
                                              maxValueControllers[deviceCode],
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
                                            // 文本输入框值变化时，更新内存中的AlarmConfig，并保存
                                            final doubleValue =
                                                double.tryParse(value) ??
                                                config.maxValue;
                                            final updatedConfig = config
                                                .copyWith(
                                                  maxValue: doubleValue,
                                                );
                                            _updateAlarmConfigAndSave(
                                              index,
                                              updatedConfig,
                                            );
                                          },
                                        ),
                                      )
                                    : const Text('-'),
                              ),
                              // 最大预警颜色
                              DataCell(
                                config.enableMaxAlarm
                                    ? InkWell(
                                        onTap: () =>
                                            _showColorPicker(index, true),
                                        child: Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: Color(
                                              int.tryParse(
                                                    config.maxAlarmColor
                                                        .replaceAll(
                                                          '#',
                                                          '0xff',
                                                        ),
                                                  ) ??
                                                  Colors.red.value,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: Colors.grey.shade400,
                                            ),
                                          ),
                                        ),
                                      )
                                    : const Text('-'),
                              ),
                              // 最小预警启用开关
                              DataCell(
                                Switch(
                                  value: config.enableMinAlarm,
                                  onChanged: (value) {
                                    final updatedConfig = config.copyWith(
                                      enableMinAlarm: value,
                                    );
                                    _updateAlarmConfigAndSave(
                                      index,
                                      updatedConfig,
                                    ); // 更改后立即保存
                                  },
                                ),
                              ),
                              // 最小预警值
                              DataCell(
                                config.enableMinAlarm
                                    ? SizedBox(
                                        width: 80,
                                        child: TextField(
                                          controller:
                                              minValueControllers[deviceCode],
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
                                            // 文本输入框值变化时，更新内存中的AlarmConfig，并保存
                                            final doubleValue =
                                                double.tryParse(value) ??
                                                config.minValue;
                                            final updatedConfig = config
                                                .copyWith(
                                                  minValue: doubleValue,
                                                );
                                            _updateAlarmConfigAndSave(
                                              index,
                                              updatedConfig,
                                            );
                                          },
                                        ),
                                      )
                                    : const Text('-'),
                              ),
                              // 最小预警颜色
                              DataCell(
                                config.enableMinAlarm
                                    ? InkWell(
                                        onTap: () =>
                                            _showColorPicker(index, false),
                                        child: Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: Color(
                                              int.tryParse(
                                                    config.minAlarmColor
                                                        .replaceAll(
                                                          '#',
                                                          '0xff',
                                                        ),
                                                  ) ??
                                                  Colors.blue.value,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: Colors.grey.shade400,
                                            ),
                                          ),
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

  @override
  void dispose() {
    _disposeControllers(); // 释放所有控制器
    _horizontalScrollController.dispose();
    _verticalScrollController.dispose();
    super.dispose();
  }
}
