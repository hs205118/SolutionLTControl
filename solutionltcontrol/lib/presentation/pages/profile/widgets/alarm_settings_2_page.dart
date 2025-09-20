import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import '../../../../data/repositories/alarm_config.dart';
import '../../../../config/config_storage.dart';
import '../../../../data/repositories/settings_repository_impl.dart';

class AlarmSettings2Page extends StatefulWidget {
  const AlarmSettings2Page({Key? key}) : super(key: key);

  @override
  State<AlarmSettings2Page> createState() => _AlarmSettings2PageState();
}

class _AlarmSettings2PageState extends State<AlarmSettings2Page> {
  List<AlarmConfig> alarmConfigs = [];
  final Map<int, TextEditingController> maxValueControllers = {};
  final Map<int, TextEditingController> minValueControllers = {};

  @override
  void initState() {
    super.initState();
    // 延迟加载，确保Provider已经初始化
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConfigs();
    });
  }

  Future<void> _loadConfigs() async {
    final settingsRepository = context.read<SettingsRepositoryImpl>();
    final savedConfigs = await ConfigStorage.loadAlarmConfigs();
    final deviceList = settingsRepository.currentConfig.deviceList;

    print('Device list length: ${deviceList.length}'); // 调试信息

    if (deviceList.isEmpty) {
      print('Warning: Device list is empty!'); // 调试信息
      return;
    }

    setState(() {
      alarmConfigs = deviceList.map((device) {
        // 查找已保存的配置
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

        // 初始化控制器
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
    await ConfigStorage.saveAlarmConfigs(alarmConfigs);
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('配置已保存')));
    }
  }

  void _updateAlarmConfig(int index, AlarmConfig newConfig) {
    setState(() {
      alarmConfigs[index] = newConfig;
    });
    _saveConfigs();
  }

  Future<void> _showColorPicker(int index, bool isMaxAlarm) async {
    final currentConfig = alarmConfigs[index];
    Color currentColor = Color(
      int.parse(
        isMaxAlarm
            ? currentConfig.maxAlarmColor.replaceAll('#', '0xff')
            : currentConfig.minAlarmColor.replaceAll('#', '0xff'),
      ),
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isMaxAlarm ? '选择最大预警颜色' : '选择最小预警颜色'),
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
            child: const Text('取消'),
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
    final settingsConfig = context.watch<SettingsRepositoryImpl>();
    final deviceList = settingsConfig.currentConfig.deviceList;

    print('Building with device count: ${deviceList.length}'); // 调试信息

    return Scaffold(
      appBar: AppBar(
        title: const Text('预警设置'),
        actions: [
          IconButton(icon: const Icon(Icons.save), onPressed: _saveConfigs),
        ],
      ),
      body: deviceList.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.warning, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    '没有找到设备数据',
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  SizedBox(height: 8),
                  Text('请确保设备列表已正确配置', style: TextStyle(color: Colors.grey)),
                ],
              ),
            )
          : alarmConfigs.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: alarmConfigs.length,
              itemBuilder: (context, index) {
                final config = alarmConfigs[index];
                final device = deviceList[index];

                return Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 4.0,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      children: [
                        // 设备名称列
                        Expanded(
                          flex: 2,
                          child: Text(
                            device.deviceName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),

                        // 最大预警开关列
                        Expanded(
                          flex: 1,
                          child: Switch(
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
                              _updateAlarmConfig(index, updatedConfig);
                            },
                          ),
                        ),

                        // 最大值列
                        Expanded(
                          flex: 1,
                          child: SizedBox(
                            height: 40,
                            child: TextField(
                              controller:
                                  maxValueControllers[config.deviceCode],
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                isDense: true,
                              ),
                              keyboardType: TextInputType.number,
                              enabled: config.enableMaxAlarm,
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
                                _updateAlarmConfig(index, updatedConfig);
                              },
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        // 最大预警颜色列
                        Expanded(
                          flex: 1,
                          child: GestureDetector(
                            onTap: config.enableMaxAlarm
                                ? () => _showColorPicker(index, true)
                                : null,
                            child: Container(
                              height: 40,
                              decoration: BoxDecoration(
                                color: config.enableMaxAlarm
                                    ? Color(
                                        int.parse(
                                          config.maxAlarmColor.replaceAll(
                                            '#',
                                            '0xff',
                                          ),
                                        ),
                                      )
                                    : Colors.grey.shade300,
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Icon(
                                Icons.color_lens,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        // 最小预警开关列
                        Expanded(
                          flex: 1,
                          child: Switch(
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
                              _updateAlarmConfig(index, updatedConfig);
                            },
                          ),
                        ),

                        // 最小值列
                        Expanded(
                          flex: 1,
                          child: SizedBox(
                            height: 40,
                            child: TextField(
                              controller:
                                  minValueControllers[config.deviceCode],
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                isDense: true,
                              ),
                              keyboardType: TextInputType.number,
                              enabled: config.enableMinAlarm,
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
                                _updateAlarmConfig(index, updatedConfig);
                              },
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        // 最小预警颜色列
                        Expanded(
                          flex: 1,
                          child: GestureDetector(
                            onTap: config.enableMinAlarm
                                ? () => _showColorPicker(index, false)
                                : null,
                            child: Container(
                              height: 40,
                              decoration: BoxDecoration(
                                color: config.enableMinAlarm
                                    ? Color(
                                        int.parse(
                                          config.minAlarmColor.replaceAll(
                                            '#',
                                            '0xff',
                                          ),
                                        ),
                                      )
                                    : Colors.grey.shade300,
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Icon(
                                Icons.color_lens,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  @override
  void dispose() {
    maxValueControllers.values.forEach((controller) => controller.dispose());
    minValueControllers.values.forEach((controller) => controller.dispose());
    super.dispose();
  }
}
