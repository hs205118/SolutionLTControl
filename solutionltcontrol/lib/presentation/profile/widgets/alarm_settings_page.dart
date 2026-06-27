import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import '../../../../data/repositories/alarm_config.dart';
import '../../../../config/config_storage_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/repositories/settings_config.dart';

import '../../../config/download_language_provider.dart';

/// 描述一个要显示在配置页面中的设备条目及其状态优先级。
class _DeviceEntry {
  final DeviceConfig device;
  final AlarmConfig config;

  /// 排序优先级：1=正在采集, 2=历史显示, 3=已配置值, 4=其余
  final int priority;

  /// 来源排序：1=本地采集, 2=远程采集, 3=巡检采集, 4=未知/未连接
  final int sourcePriority;

  /// 是否已连接
  final bool connected;

  const _DeviceEntry({
    required this.device,
    required this.config,
    required this.priority,
    required this.sourcePriority,
    required this.connected,
  });
}

class AlarmSettingsPage extends StatefulWidget {
  final MultiCommManager multi;

  /// raw_data_monitor 页面当前缓存中的设备 ID 集合（历史显示判定用）
  final Set<String>? cachedDeviceIds;

  const AlarmSettingsPage({
    super.key,
    required this.multi,
    this.cachedDeviceIds,
  });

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

  /// 全量显示开关
  bool _showAll = false;

  /// 搜索关键词
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadConfigs();
  }

  // 安全的颜色解析方法
  Color _parseColor(String colorString) {
    try {
      if (colorString.isEmpty) return Colors.red;
      String cleanColorString = colorString.replaceAll('#', '');
      if (cleanColorString.length == 6) {
        return Color(int.parse('0xff$cleanColorString'));
      } else if (cleanColorString.length == 8) {
        return Color(int.parse('0x$cleanColorString'));
      } else {
        return Colors.red;
      }
    } catch (e) {
      return Colors.red;
    }
  }

  /// 返回当前所有已连接 manager 的 getConfigDeviceCode()
  Set<int> _getConnectedDeviceCodes() {
    try {
      return widget.multi.managers
          .where((m) => m.status == CommStatus.connected)
          .map((m) => m.getConfigDeviceCode())
          .where((c) => c >= 0)
          .toSet();
    } catch (e) {
      return {};
    }
  }

  /// 返回本地采集、远程采集、巡检采集中已接收过数据的设备配置码。
  Set<int> _getReceivedDeviceCodes() {
    try {
      final configStorageProvider = context.read<ConfigStorageProvider>();
      return {
        ...widget.multi.managers
            .where((m) => m.getLastPacket() != null)
            .map((m) => m.getConfigDeviceCode())
            .where((c) => c >= 0),
        ...configStorageProvider.observedDeviceCodes,
      };
    } catch (e) {
      return {};
    }
  }

  /// 返回正在接收数据的 manager 的 deviceCode 集合
  Set<int> _getReceivingDeviceCodes() {
    try {
      return widget.multi.managers
          .where((m) =>
              m.status == CommStatus.connected &&
              m.recvStatus == CommDataRecvStatus.recving)
          .map((m) => m.getConfigDeviceCode())
          .where((c) => c >= 0)
          .toSet();
    } catch (e) {
      return {};
    }
  }

  /// 返回指定 deviceCode 对应且来源优先级最高的 manager。
  ICommManager? _managerForDeviceCode(int deviceCode) {
    try {
      final managers = widget.multi.managers
          .where((m) => m.getConfigDeviceCode() == deviceCode)
          .toList()
        ..sort((a, b) => _sourcePriorityForUsage(a.usage)
            .compareTo(_sourcePriorityForUsage(b.usage)));
      return managers.isEmpty ? null : managers.first;
    } catch (_) {
      return null;
    }
  }

  int _sourcePriorityForUsage(CommManagerUsage usage) {
    switch (usage) {
      case CommManagerUsage.monitorBoardLocal:
        return 1;
      case CommManagerUsage.normalCollection:
        return 2;
      case CommManagerUsage.liteCollection:
        return 2;
      case CommManagerUsage.inspection:
        return 3;
    }
  }

  /// 来源排序：本地采集 -> 远程采集 -> 巡检采集 -> 未知/未连接。
  int _sourcePriority(int deviceCode) {
    final manager = _managerForDeviceCode(deviceCode);
    return manager == null ? 4 : _sourcePriorityForUsage(manager.usage);
  }

  /// 判断某 deviceCode 是否已在采集页显示过数据。
  bool _hasReceivedData(int deviceCode, Set<int> receivedCodes) {
    if (receivedCodes.contains(deviceCode)) {
      return true;
    }
    final managers = widget.multi.managers
        .where((m) => m.getConfigDeviceCode() == deviceCode);
    for (final manager in managers) {
      if (widget.cachedDeviceIds?.contains(manager.getDeviceId()) == true) {
        return true;
      }
      if (manager.getLastPacket() != null) {
        return true;
      }
    }
    return false;
  }

  /// 判断某 AlarmConfig 是否已配置了非默认值
  bool _hasConfiguredValue(AlarmConfig cfg) {
    return cfg.enableMaxAlarm || cfg.enableMinAlarm;
  }

  /// 配置设置页不能只依赖当前下载配置包里的 deviceList：本地采集、远程采集、
  /// 巡检采集可能已经从数据包中解析出了设备码，但该设备码没有出现在当前
  /// deviceList 中。这里先放入当前语言配置包中的设备，再把所有已接收数据的
  /// manager.lastPacket 合并进去，确保非全量模式也能显示这些“由数据推断”的设备。
  List<DeviceConfig> _buildDisplayDeviceList(
    DownloadConfigProvider settingsRepository,
    ConfigStorageProvider configStorageProvider,
  ) {
    final configPackageDeviceCodes = settingsRepository
        .currentSettingsConfigData.deviceList
        .map((device) => device.deviceCode)
        .toSet();
    final devicesByCode = <int, DeviceConfig>{
      for (final device
          in settingsRepository.currentSettingsConfigData.deviceList)
        device.deviceCode: device,
    };

    for (final observed in configStorageProvider.observedDeviceConfigs) {
      final name = observed.deviceName.trim();
      if (name.isEmpty) continue;
      final existing = devicesByCode[observed.deviceCode];
      if (existing != null && existing.deviceName.trim().isNotEmpty) {
        continue;
      }
      devicesByCode[observed.deviceCode] = DeviceConfig(
        deviceCode: observed.deviceCode,
        deviceName: name,
        listUnit: existing?.listUnit ?? const [],
      );
    }

    for (final manager in widget.multi.managers) {
      final packet = manager.getLastPacket();
      if (packet == null || packet.mtypeCode < 0) {
        continue;
      }
      if (configPackageDeviceCodes.contains(packet.mtypeCode)) {
        continue;
      }

      // 如果当前配置包能用设备码查到当前语言名称，优先使用配置包名称；
      // 查不到时退回数据包名称，再退回蓝牙/连接显示名，避免列表空白。
      final fallbackName = packet.deviceName.trim().isNotEmpty
          ? packet.deviceName
          : manager.getShowName();
      final localizedName = settingsRepository
          .getDeviceName(packet.mtypeCode, fallbackName)
          .trim();
      devicesByCode[packet.mtypeCode] = DeviceConfig(
        deviceCode: packet.mtypeCode,
        deviceName:
            localizedName.isNotEmpty ? localizedName : '${packet.mtypeCode}',
        listUnit: const [],
      );
    }

    return devicesByCode.values.toList()
      ..sort((a, b) => a.deviceCode.compareTo(b.deviceCode));
  }

  Future<void> _loadConfigs() async {
    try {
      setState(() {
        _isLoading = true;
        _hasError = false;
      });

      final configStorageProvider = context.read<ConfigStorageProvider>();
      final settingsRepository = context.read<DownloadConfigProvider>();
      await configStorageProvider.hydrateObservedDevicesFromLocalHistory(
        settingsRepository,
      );
      final deviceList =
          _buildDisplayDeviceList(settingsRepository, configStorageProvider);

      _disposeControllers();
      final List<AlarmConfig> configs = [];

      for (final device in deviceList) {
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
          _showAll = configStorageProvider.alarmSettingsShowAll;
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
        //配置已保存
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

  Future<void> _updateShowAll(bool value) async {
    setState(() => _showAll = value);
    try {
      await context
          .read<ConfigStorageProvider>()
          .saveAlarmSettingsShowAll(value);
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
    int deviceCode,
    AlarmConfig newConfig,
  ) {
    final idx = alarmConfigs.indexWhere((c) => c.deviceCode == deviceCode);
    if (idx >= 0) {
      setState(() => alarmConfigs[idx] = newConfig);
    } else {
      // 推断设备可能是在配置页打开后才由数据包合并进列表的；
      // 此时 alarmConfigs 里还没有对应项，需要先补入再保存。
      setState(() => alarmConfigs.add(newConfig));
    }
    _saveConfigs(configStorageProvider);
  }

  Future<void> _showColorPicker(
    ConfigStorageProvider configStorageProvider,
    int deviceCode,
    bool isMaxAlarm,
  ) async {
    final currentConfig =
        alarmConfigs.firstWhere((c) => c.deviceCode == deviceCode);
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
            child: Text(lang.translate('common.cancel')),
          ),
          TextButton(
            onPressed: () {
              String hex(int value) => value.toRadixString(16).padLeft(2, '0');
              int colorComponent(double value) =>
                  (value * 255).round().clamp(0, 255).toInt();
              final colorString = '#${hex(colorComponent(currentColor.r))}'
                  '${hex(colorComponent(currentColor.g))}'
                  '${hex(colorComponent(currentColor.b))}';
              final updatedConfig = AlarmConfig(
                deviceCode: currentConfig.deviceCode,
                enableMaxAlarm: currentConfig.enableMaxAlarm,
                maxValue: currentConfig.maxValue,
                maxAlarmColor:
                    isMaxAlarm ? colorString : currentConfig.maxAlarmColor,
                enableMinAlarm: currentConfig.enableMinAlarm,
                minValue: currentConfig.minValue,
                minAlarmColor:
                    isMaxAlarm ? currentConfig.minAlarmColor : colorString,
              );
              _updateAlarmConfig(
                  configStorageProvider, deviceCode, updatedConfig);
              Navigator.pop(context);
            },
            child: Text(lang.translate('common.confirm')),
          ),
        ],
      ),
    );
  }

  /// 构建并排序要展示的设备列表
  List<_DeviceEntry> _buildSortedEntries(
    List<DeviceConfig> allDevices,
    Set<int> connectedCodes,
    Set<int> receivingCodes,
    Set<int> receivedCodes,
  ) {
    final entries = <_DeviceEntry>[];

    for (final device in allDevices) {
      final isConnected = connectedCodes.contains(device.deviceCode);
      final hasReceivedData =
          _hasReceivedData(device.deviceCode, receivedCodes);

      // 非全量模式：只显示已连接设备和已接收过数据的设备。
      if (!_showAll && !isConnected && !hasReceivedData) {
        continue;
      }

      final config = alarmConfigs.firstWhere(
        (c) => c.deviceCode == device.deviceCode,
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

      // 搜索过滤
      if (_searchQuery.isNotEmpty &&
          !device.deviceName
              .toLowerCase()
              .contains(_searchQuery.toLowerCase())) {
        continue;
      }

      int priority;
      if (isConnected && receivingCodes.contains(device.deviceCode)) {
        priority = 1; // 正在采集
      } else if (isConnected || hasReceivedData) {
        priority = 2; // 已连接（未采集）或已接收过数据
      } else if (_hasConfiguredValue(config)) {
        priority = 3; // 已配置值
      } else {
        priority = 4; // 其余
      }

      entries.add(_DeviceEntry(
        device: device,
        config: config,
        priority: priority,
        sourcePriority: _sourcePriority(device.deviceCode),
        connected: isConnected,
      ));
    }

    entries.sort((a, b) {
      final priorityCompare = a.priority.compareTo(b.priority);
      if (priorityCompare != 0) return priorityCompare;
      final sourceCompare = a.sourcePriority.compareTo(b.sourcePriority);
      if (sourceCompare != 0) return sourceCompare;
      return a.device.deviceCode.compareTo(b.device.deviceCode);
    });
    return entries;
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
          Text(lang.translate('load_failed'),
              style: TextStyle(fontSize: 18, color: Colors.red[700])),
          const SizedBox(height: 8),
          Text(_errorMessage,
              style: const TextStyle(color: Colors.grey),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton(
              onPressed: _loadConfigs, child: Text(lang.translate('reload'))),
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
          Text(lang.translate('no_connected_devices'),
              style: const TextStyle(fontSize: 18, color: Colors.grey)),
          const SizedBox(height: 8),
          Text(lang.translate('connect_devices_first'),
              style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  /// 优先级标签颜色
  Color _priorityBadgeColor(int priority) {
    switch (priority) {
      case 1:
        return Colors.green;
      case 2:
        return Colors.blue;
      case 3:
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  String _priorityBadgeLabel(int priority, DownloadLanguageProvider lang) {
    switch (priority) {
      case 1:
        return lang.translate('config_page.status_receiving');
      case 2:
        return lang.translate('config_page.status_connected');
      case 3:
        return lang.translate('config_page.status_configured');
      default:
        return lang.translate('config_page.status_other');
    }
  }

  Widget _buildToolbar(DownloadLanguageProvider lang) {
    return Padding(
      // 这里是配置设置子页内容与顶部 TabBar 之间的距离；去掉子页空 AppBar 后，
      // 只保留 8px 顶部内边距，让全量开关和搜索框更贴近顶部且与忽略设置一致。
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          // 全量显示开关行：预警设置和忽略设置共用同一种纵向布局，
          // 避免一个横向挤在搜索框旁、一个单独成行导致视觉不一致。
          Row(
            children: [
              Text(lang.translate('config_page.show_all')),
              Switch(
                value: _showAll,
                onChanged: _updateShowAll,
              ),
            ],
          ),
          // 搜索框单独占一整行，和忽略设置保持一致；长语言文案不会挤压开关。
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, size: 20),
              hintText: lang.translate('config_page.search_hint'),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceList(ConfigStorageProvider configStorageProvider) {
    final lang = context.read<DownloadLanguageProvider>();
    final settingsConfig = context.watch<DownloadConfigProvider>();
    final deviceList =
        _buildDisplayDeviceList(settingsConfig, configStorageProvider);
    final connectedCodes = _getConnectedDeviceCodes();
    final receivingCodes = _getReceivingDeviceCodes();
    final receivedCodes = _getReceivedDeviceCodes();

    final entries = _buildSortedEntries(
      deviceList,
      connectedCodes,
      receivingCodes,
      receivedCodes,
    );

    if (entries.isEmpty) {
      return Column(
        children: [
          _buildToolbar(lang),
          Expanded(child: _buildEmptyDeviceWidget()),
        ],
      );
    }

    return Column(
      children: [
        _buildToolbar(lang),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadConfigs,
            child: ListView.builder(
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                final config = entry.config;
                final device = entry.device;
                return Card(
                  margin: const EdgeInsets.all(8.0),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                device.deviceName,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8.0, vertical: 4.0),
                              decoration: BoxDecoration(
                                color: _priorityBadgeColor(entry.priority)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _priorityBadgeLabel(entry.priority, lang),
                                style: TextStyle(
                                  color: _priorityBadgeColor(entry.priority),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 最大预警设置
                        Row(
                          children: [
                            Text(lang.translate('enable_max_alarm')),
                            const Spacer(),
                            Switch(
                              value: config.enableMaxAlarm,
                              onChanged: (value) {
                                final updatedConfig =
                                    config.copyWith(enableMaxAlarm: value);
                                _updateAlarmConfig(configStorageProvider,
                                    device.deviceCode, updatedConfig);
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
                                      maxValueControllers[device.deviceCode],
                                  decoration: InputDecoration(
                                    labelText:
                                        lang.translate('max_value_label'),
                                    border: const OutlineInputBorder(),
                                  ),
                                  keyboardType: TextInputType.number,
                                  onChanged: (value) {
                                    final doubleValue =
                                        double.tryParse(value) ??
                                            config.maxValue;
                                    _updateAlarmConfig(
                                      configStorageProvider,
                                      device.deviceCode,
                                      config.copyWith(maxValue: doubleValue),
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
                                      device.deviceCode,
                                      true),
                                  child: Container(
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
                                            color: Colors.white),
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
                            Text(lang.translate('enable_min_alarm')),
                            const Spacer(),
                            Switch(
                              value: config.enableMinAlarm,
                              onChanged: (value) {
                                final updatedConfig =
                                    config.copyWith(enableMinAlarm: value);
                                _updateAlarmConfig(configStorageProvider,
                                    device.deviceCode, updatedConfig);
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
                                      minValueControllers[device.deviceCode],
                                  decoration: InputDecoration(
                                    labelText:
                                        lang.translate('min_value_label'),
                                    border: const OutlineInputBorder(),
                                  ),
                                  keyboardType: TextInputType.number,
                                  onChanged: (value) {
                                    final doubleValue =
                                        double.tryParse(value) ??
                                            config.minValue;
                                    _updateAlarmConfig(
                                      configStorageProvider,
                                      device.deviceCode,
                                      config.copyWith(minValue: doubleValue),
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
                                      device.deviceCode,
                                      false),
                                  child: Container(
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
                                            color: Colors.white),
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
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final configStorageProvider = context.read<ConfigStorageProvider>();

    return Scaffold(
      // SettingConfigPage 已经提供了标题和 TabBar；子页不再放空 AppBar，
      // 否则 TabBarView 内容顶部会多出一整条空白工具栏。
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
    _searchController.dispose();
    super.dispose();
  }
}
