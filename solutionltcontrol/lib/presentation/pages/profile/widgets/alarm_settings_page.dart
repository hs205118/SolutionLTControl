import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import '../../../../data/repositories/alarm_config.dart';
import '../../../../config/config_storage.dart';
import '../../../../services/communication/multi_comm_manager.dart';

class AlarmSettingsPage extends StatefulWidget {
  final MultiCommManager multi;

  const AlarmSettingsPage({Key? key, required this.multi}) : super(key: key);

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
    // 延迟加载，确保Provider已经初始化
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadConfigs();
    });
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

  Future<void> _loadConfigs() async {
    final settingsRepository = context.read<ConfigProvider>();
    final savedConfigs = await ConfigStorage.loadAlarmConfigs();
    final deviceList = settingsRepository.currentSettingsConfigData.deviceList;

    if (deviceList.isEmpty) {
      return;
    }

    setState(() {
      alarmConfigs = deviceList.map((device) {
        // 查找已保存的配置
        final savedConfig = savedConfigs.firstWhere(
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
    Color currentColor = _parseColor(
      isMaxAlarm ? currentConfig.maxAlarmColor : currentConfig.minAlarmColor,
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
    final settingsConfig = context.watch<ConfigProvider>();
    final deviceList = settingsConfig.currentSettingsConfigData.deviceList;

    return Scaffold(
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
          : ListView.builder(
              itemCount: deviceList.length,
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
                                      color: _parseColor(config.maxAlarmColor),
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
                                      color: _parseColor(config.minAlarmColor),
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
