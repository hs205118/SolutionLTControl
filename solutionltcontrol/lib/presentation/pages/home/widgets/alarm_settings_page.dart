import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../../../../data/repositories/alarm_config.dart';
import '../../../../config/config_storage.dart';
import '../../../../data/repositories/settings_repository_impl.dart';
import 'package:provider/provider.dart';

import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../../../../data/repositories/alarm_config.dart';
import '../../../../config/config_storage.dart';
import '../../../../data/repositories/settings_repository_impl.dart';
import 'package:provider/provider.dart';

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConfigs();
    });
  }

  Future<void> _loadConfigs() async {
    final settingsRepository = context.read<SettingsRepositoryImpl>();
    final savedConfigs = await ConfigStorage.loadAlarmConfigs();
    final deviceList = settingsRepository.currentConfig.deviceList;

    if (deviceList.isEmpty) {
      print('Warning: Device list is empty!');
      setState(() {
        alarmConfigs.clear();
        // 清理所有控制器，避免内存泄漏或显示不相关的旧数据
        maxValueControllers.values.forEach(
          (controller) => controller.dispose(),
        );
        minValueControllers.values.forEach(
          (controller) => controller.dispose(),
        );
        maxValueControllers.clear();
        minValueControllers.clear();
      });
      return;
    }

    // 在重新加载前，先清空并释放旧的控制器
    maxValueControllers.values.forEach((controller) => controller.dispose());
    minValueControllers.values.forEach((controller) => controller.dispose());
    maxValueControllers.clear();
    minValueControllers.clear();

    setState(() {
      alarmConfigs = deviceList.map((device) {
        deviceNames[device.deviceCode] = device.deviceName; // 缓存设备名称

        // 尝试从已保存的配置中查找，如果没有，则使用设备默认值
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

        // 创建并初始化控制器
        maxValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.maxValue.toString(),
        );
        minValueControllers[device.deviceCode] = TextEditingController(
          text: savedConfig.minValue.toString(),
        );

        return savedConfig;
      }).toList();
    });
  }

  Future<void> _saveConfigs() async {
    // 遍历所有 alarmConfigs，从对应的 TextEditingController 中读取最新值
    final List<AlarmConfig> updatedAlarmConfigs = [];
    for (int i = 0; i < alarmConfigs.length; i++) {
      AlarmConfig currentConfig = alarmConfigs[i];
      final deviceCode = currentConfig.deviceCode;

      // 从控制器中读取最大预警值
      final String? maxText = maxValueControllers[deviceCode]?.text;
      final double? parsedMaxValue = double.tryParse(maxText ?? '');
      if (parsedMaxValue != null && parsedMaxValue != currentConfig.maxValue) {
        currentConfig = currentConfig.copyWith(maxValue: parsedMaxValue);
      } else if (maxText != null &&
          maxText.isNotEmpty &&
          parsedMaxValue == null) {
        // 如果用户输入了无效的数字，可以显示错误或忽略
        print('Warning: Invalid max value for device $deviceCode: $maxText');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '设备 ${deviceNames[deviceCode] ?? '未知'} 的最大预警值 "$maxText" 无效，请检查。',
              ),
            ),
          );
        }
        return; // 阻止保存，直到用户输入有效值
      }

      // 从控制器中读取最小预警值
      final String? minText = minValueControllers[deviceCode]?.text;
      final double? parsedMinValue = double.tryParse(minText ?? '');
      if (parsedMinValue != null && parsedMinValue != currentConfig.minValue) {
        currentConfig = currentConfig.copyWith(minValue: parsedMinValue);
      } else if (minText != null &&
          minText.isNotEmpty &&
          parsedMinValue == null) {
        print('Warning: Invalid min value for device $deviceCode: $minText');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '设备 ${deviceNames[deviceCode] ?? '未知'} 的最小预警值 "$minText" 无效，请检查。',
              ),
            ),
          );
        }
        return; // 阻止保存，直到用户输入有效值
      }
      updatedAlarmConfigs.add(currentConfig);
    }

    // 更新内存中的 alarmConfigs
    setState(() {
      alarmConfigs = updatedAlarmConfigs;
    });

    await ConfigStorage.saveAlarmConfigs(alarmConfigs); // 现在保存更新后的列表
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('配置已保存')));
    }
  }

  void _updateAlarmConfig(int index, AlarmConfig newConfig) {
    setState(() {
      alarmConfigs[index] = newConfig;
      // 颜色更新后，需要确保TextField的文本控制器也更新（虽然颜色没有TextField）
      // 如果颜色选择影响到其他文本值，这里需要同步更新控制器
      // 例如：maxValueControllers[newConfig.deviceCode]?.text = newConfig.maxValue.toString();
    });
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
      initialColor = Colors.red; // 解析失败时提供一个默认颜色
    }

    Color tempPickerColor = initialColor; // 存储用户在拾色器中选择的临时颜色

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isMaxAlarm ? '选择最大预警颜色' : '选择最小预警颜色'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: tempPickerColor,
            onColorChanged: (color) {
              tempPickerColor = color; // 更新临时颜色
            },
            pickerAreaHeightPercent: 0.8,
            enableAlpha: false, // 通常颜色预警不需要透明度
            displayThumbColor: true,
            paletteType: PaletteType.hsvWithHue, // 更美观的调色板
            labelTypes: const [], // 不显示颜色值的文本标签
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              // 将选中的颜色转换成 #RRGGBB 格式
              final colorString =
                  '#${tempPickerColor.value.toRadixString(16).substring(2).toUpperCase()}';

              final updatedConfig = currentConfig.copyWith(
                maxAlarmColor: isMaxAlarm ? colorString : null,
                minAlarmColor: isMaxAlarm ? null : colorString,
              );
              _updateAlarmConfig(index, updatedConfig);
              Navigator.pop(context);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 监听设备列表，当设备列表变化时，_loadConfigs 会被触发，重新加载配置
    final settingsRepository = context.watch<SettingsRepositoryImpl>();
    final deviceList = settingsRepository.currentConfig.deviceList;

    return Scaffold(
      appBar: AppBar(
        title: const Text('预警设置'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saveConfigs,
            tooltip: '保存所有设置',
          ),
        ],
      ),
      body: deviceList.isEmpty
          ? _buildEmptyState()
          : alarmConfigs.isEmpty
          // 添加加载状态判断
          ? const Center(child: CircularProgressIndicator())
          : _buildAlarmConfigTable(),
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

  Widget _buildAlarmConfigTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: MediaQuery.of(context).size.width,
        ),
        child: DataTable(
          columnSpacing: 12,
          dataRowMinHeight: 60,
          dataRowMaxHeight: 80,
          headingRowColor: MaterialStateProperty.resolveWith<Color?>((
            Set<MaterialState> states,
          ) {
            if (states.contains(MaterialState.hovered)) {
              return Theme.of(context).colorScheme.primary.withOpacity(0.08);
            }
            return Theme.of(context).colorScheme.primary.withOpacity(0.1);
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
          rows: List<DataRow>.generate(alarmConfigs.length, (index) {
            final config = alarmConfigs[index];
            final deviceCode = config.deviceCode;

            // 确保控制器已存在且文本与当前配置值同步
            // 每次构建DataRow时，都会检查并更新TextField的显示值
            // 这解决了在用户输入后，如果页面重建（例如滚动导致widget销毁重建），
            // TextField显示旧值的问题，因为控制器在_loadConfigs时已初始化
            // 并且其text值与config同步。
            // 在这里不再需要显式地检查并重新设置controller.text，
            // 因为_loadConfigs已经确保了初始状态，且_saveConfigs会读取最新值。
            // 这里的判断是为了处理可能的异步更新导致的显示不一致，但如果控制器绑定正确，理论上不应发生。
            if (!maxValueControllers.containsKey(deviceCode)) {
              maxValueControllers[deviceCode] = TextEditingController(
                text: config.maxValue.toString(),
              );
            } else if (maxValueControllers[deviceCode]!.text !=
                    config.maxValue.toString() &&
                !maxValueControllers[deviceCode]!.hasListeners) {
              // 仅在控制器文本与配置不符且用户未编辑时更新
              // 避免覆盖用户正在输入的内容
              maxValueControllers[deviceCode]!.text = config.maxValue
                  .toString();
            }

            if (!minValueControllers.containsKey(deviceCode)) {
              minValueControllers[deviceCode] = TextEditingController(
                text: config.minValue.toString(),
              );
            } else if (minValueControllers[deviceCode]!.text !=
                    config.minValue.toString() &&
                !minValueControllers[deviceCode]!.hasListeners) {
              minValueControllers[deviceCode]!.text = config.minValue
                  .toString();
            }

            return DataRow(
              cells: [
                DataCell(
                  Text(
                    deviceNames[deviceCode] ?? '未知设备',
                    style: const TextStyle(fontWeight: FontWeight.w500),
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
                      _updateAlarmConfig(index, updatedConfig);
                    },
                  ),
                ),
                // 最大预警值
                DataCell(
                  config.enableMaxAlarm
                      ? SizedBox(
                          width: 80,
                          child: TextField(
                            controller: maxValueControllers[deviceCode],
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ), // 允许负数和小数
                            onChanged: (value) {
                              // onChanged在这里不做任何操作是正确的，因为值会在_saveConfigs中从控制器读取
                            },
                          ),
                        )
                      : const Text('-'),
                ),
                // 最大预警颜色
                DataCell(
                  config.enableMaxAlarm
                      ? InkWell(
                          onTap: () => _showColorPicker(index, true),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Color(
                                int.tryParse(
                                      // 使用tryParse避免崩溃
                                      config.maxAlarmColor.replaceAll(
                                        '#',
                                        '0xff',
                                      ),
                                    ) ??
                                    Colors.red.value, // 解析失败时默认红色
                              ),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.grey.shade400),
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
                      _updateAlarmConfig(index, updatedConfig);
                    },
                  ),
                ),
                // 最小预警值
                DataCell(
                  config.enableMinAlarm
                      ? SizedBox(
                          width: 80,
                          child: TextField(
                            controller: minValueControllers[deviceCode],
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ), // 允许负数和小数
                            onChanged: (value) {
                              // onChanged在这里不做任何操作是正确的，因为值会在_saveConfigs中从控制器读取
                            },
                          ),
                        )
                      : const Text('-'),
                ),
                // 最小预警颜色
                DataCell(
                  config.enableMinAlarm
                      ? InkWell(
                          onTap: () => _showColorPicker(index, false),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Color(
                                int.tryParse(
                                      // 使用tryParse避免崩溃
                                      config.minAlarmColor.replaceAll(
                                        '#',
                                        '0xff',
                                      ),
                                    ) ??
                                    Colors.blue.value, // 解析失败时默认蓝色
                              ),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.grey.shade400),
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
    );
  }

  @override
  void dispose() {
    // 确保释放所有控制器以避免内存泄漏
    maxValueControllers.values.forEach((controller) => controller.dispose());
    minValueControllers.values.forEach((controller) => controller.dispose());
    super.dispose();
  }
}
