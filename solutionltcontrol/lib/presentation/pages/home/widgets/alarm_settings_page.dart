// alarm_settings_page.dart - 预警设置页面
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
  final Map<int, TextEditingController> maxValueControllers = {};
  final Map<int, TextEditingController> minValueControllers = {};

  @override
  void initState() {
    super.initState();
    _loadConfigs();
  }

  Future<void> _loadConfigs() async {
    final settingsConfig = context.watch<SettingsRepositoryImpl>();

    final savedConfigs = await ConfigStorage.loadAlarmConfigs();
    final deviceList = settingsConfig.currentConfig.deviceList;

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

    return Scaffold(
      appBar: AppBar(
        title: const Text('预警设置'),
        actions: [
          IconButton(icon: const Icon(Icons.save), onPressed: _saveConfigs),
        ],
      ),
      body: alarmConfigs.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: alarmConfigs.length,
              itemBuilder: (context, index) {
                final config = alarmConfigs[index];
                final device = deviceList[index];

                return Card(
                  margin: const EdgeInsets.all(8.0),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          device.deviceName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 16),

                        // 最大预警设置
                        Row(
                          children: [
                            const Text('启用最大预警值'),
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
                                _updateAlarmConfig(index, updatedConfig);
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
                                child: TextField(
                                  controller:
                                      maxValueControllers[config.deviceCode],
                                  decoration: const InputDecoration(
                                    labelText: '最大值',
                                    border: OutlineInputBorder(),
                                  ),
                                  keyboardType: TextInputType.number,
                                  onChanged: (value) {
                                    final doubleValue =
                                        double.tryParse(value) ??
                                        config.maxValue;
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
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 1,
                                child: GestureDetector(
                                  onTap: () => _showColorPicker(index, true),
                                  child: Container(
                                    height: 50,
                                    decoration: BoxDecoration(
                                      color: Color(
                                        int.parse(
                                          config.maxAlarmColor.replaceAll(
                                            '#',
                                            '0xff',
                                          ),
                                        ),
                                      ),
                                      border: Border.all(color: Colors.grey),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Center(
                                      child: Text(
                                        '预警颜色',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    ),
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
                            const Text('启用最小预警值'),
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
                                _updateAlarmConfig(index, updatedConfig);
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
                                child: TextField(
                                  controller:
                                      minValueControllers[config.deviceCode],
                                  decoration: const InputDecoration(
                                    labelText: '最小值',
                                    border: OutlineInputBorder(),
                                  ),
                                  keyboardType: TextInputType.number,
                                  onChanged: (value) {
                                    final doubleValue =
                                        double.tryParse(value) ??
                                        config.minValue;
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
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 1,
                                child: GestureDetector(
                                  onTap: () => _showColorPicker(index, false),
                                  child: Container(
                                    height: 50,
                                    decoration: BoxDecoration(
                                      color: Color(
                                        int.parse(
                                          config.minAlarmColor.replaceAll(
                                            '#',
                                            '0xff',
                                          ),
                                        ),
                                      ),
                                      border: Border.all(color: Colors.grey),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Center(
                                      child: Text(
                                        '预警颜色',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    ),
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
  void dispose() {
    maxValueControllers.values.forEach((controller) => controller.dispose());
    minValueControllers.values.forEach((controller) => controller.dispose());
    super.dispose();
  }
}
