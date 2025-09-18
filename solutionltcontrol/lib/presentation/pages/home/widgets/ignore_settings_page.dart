// ignore_settings_page.dart - 忽略设置页面
import 'package:flutter/material.dart';
import '../../../../data/repositories/ignore_config.dart';
import '../../../../config/config_storage.dart';
import '../../../../data/repositories/settings_repository_impl.dart';
import 'package:provider/provider.dart';

class IgnoreSettingsPage extends StatefulWidget {
  const IgnoreSettingsPage({Key? key}) : super(key: key);

  @override
  State<IgnoreSettingsPage> createState() => _IgnoreSettingsPageState();
}

class _IgnoreSettingsPageState extends State<IgnoreSettingsPage> {
  List<IgnoreConfig> ignoreConfigs = [];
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
    final savedConfigs = await ConfigStorage.loadIgnoreConfigs();
    final deviceList = settingsRepository.currentConfig.deviceList;

    print('Device list length: ${deviceList.length}'); // 调试信息

    if (deviceList.isEmpty) {
      print('Warning: Device list is empty!'); // 调试信息
      return;
    }

    setState(() {
      ignoreConfigs = deviceList.map((device) {
        // 查找已保存的配置
        final savedConfig = savedConfigs.firstWhere(
          (config) => config.deviceCode == device.deviceCode,
          orElse: () => IgnoreConfig(
            deviceCode: device.deviceCode,
            enableMaxIgnore: false,
            maxValue: 100.0,
            enableMinIgnore: false,
            minValue: 0.0,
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
    await ConfigStorage.saveIgnoreConfigs(ignoreConfigs);
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('配置已保存')));
    }
  }

  void _updateIgnoreConfig(int index, IgnoreConfig newConfig) {
    setState(() {
      ignoreConfigs[index] = newConfig;
    });
    _saveConfigs();
  }

  @override
  Widget build(BuildContext context) {
    final settingsConfig = context.watch<SettingsRepositoryImpl>();
    final deviceList = settingsConfig.currentConfig.deviceList;

    return Scaffold(
      appBar: AppBar(
        title: const Text('忽略设置'),
        actions: [
          IconButton(icon: const Icon(Icons.save), onPressed: _saveConfigs),
        ],
      ),
      body: ignoreConfigs.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: ignoreConfigs.length,
              itemBuilder: (context, index) {
                final config = ignoreConfigs[index];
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

                        // 最大值忽略设置
                        Row(
                          children: [
                            const Text('启用最大值忽略设置'),
                            const Spacer(),
                            Switch(
                              value: config.enableMaxIgnore,
                              onChanged: (value) {
                                final updatedConfig = IgnoreConfig(
                                  deviceCode: config.deviceCode,
                                  enableMaxIgnore: value,
                                  maxValue: config.maxValue,
                                  enableMinIgnore: config.enableMinIgnore,
                                  minValue: config.minValue,
                                );
                                _updateIgnoreConfig(index, updatedConfig);
                              },
                            ),
                          ],
                        ),

                        if (config.enableMaxIgnore) ...[
                          const SizedBox(height: 8),
                          TextField(
                            controller: maxValueControllers[config.deviceCode],
                            decoration: const InputDecoration(
                              labelText: '最大值',
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (value) {
                              final doubleValue =
                                  double.tryParse(value) ?? config.maxValue;
                              final updatedConfig = IgnoreConfig(
                                deviceCode: config.deviceCode,
                                enableMaxIgnore: config.enableMaxIgnore,
                                maxValue: doubleValue,
                                enableMinIgnore: config.enableMinIgnore,
                                minValue: config.minValue,
                              );
                              _updateIgnoreConfig(index, updatedConfig);
                            },
                          ),
                        ],

                        const SizedBox(height: 16),

                        // 最小值忽略设置
                        Row(
                          children: [
                            const Text('启用最小值忽略设置'),
                            const Spacer(),
                            Switch(
                              value: config.enableMinIgnore,
                              onChanged: (value) {
                                final updatedConfig = IgnoreConfig(
                                  deviceCode: config.deviceCode,
                                  enableMaxIgnore: config.enableMaxIgnore,
                                  maxValue: config.maxValue,
                                  enableMinIgnore: value,
                                  minValue: config.minValue,
                                );
                                _updateIgnoreConfig(index, updatedConfig);
                              },
                            ),
                          ],
                        ),

                        if (config.enableMinIgnore) ...[
                          const SizedBox(height: 8),
                          TextField(
                            controller: minValueControllers[config.deviceCode],
                            decoration: const InputDecoration(
                              labelText: '最小值',
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (value) {
                              final doubleValue =
                                  double.tryParse(value) ?? config.minValue;
                              final updatedConfig = IgnoreConfig(
                                deviceCode: config.deviceCode,
                                enableMaxIgnore: config.enableMaxIgnore,
                                maxValue: config.maxValue,
                                enableMinIgnore: config.enableMinIgnore,
                                minValue: doubleValue,
                              );
                              _updateIgnoreConfig(index, updatedConfig);
                            },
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

// 使用示例
// main.dart 中的使用方式
/*
void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: ConfigMenuPage(),
    );
  }
}

class ConfigMenuPage extends StatelessWidget {
  final SettingsRepositoryImpl settingsRepository = SettingsRepositoryImpl();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('配置管理'),
      ),
      body: ListView(
        children: [
          ListTile(
            title: Text('预警设置'),
            subtitle: Text('配置设备预警参数'),
            leading: Icon(Icons.warning),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AlarmSettingsPage(
                    settingsRepository: settingsRepository,
                  ),
                ),
              );
            },
          ),
          ListTile(
            title: Text('忽略设置'),
            subtitle: Text('配置设备忽略参数'),
            leading: Icon(Icons.visibility_off),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => IgnoreSettingsPage(
                    settingsRepository: settingsRepository,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
*/
