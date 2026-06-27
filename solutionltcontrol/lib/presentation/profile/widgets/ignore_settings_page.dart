// ignore_settings_page.dart - 忽略设置页面（含全量显示、排序、搜索）
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import '../../../../data/repositories/ignore_config.dart';
import '../../../../data/repositories/settings_config.dart';
import '../../../../config/config_storage_provider.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';

import '../../../config/download_language_provider.dart';

/// 描述一个要显示在忽略配置页面中的设备条目及其状态优先级。
class _IgnoreDeviceEntry {
  final DeviceConfig device;
  final IgnoreConfig config;

  /// 排序优先级：1=正在采集, 2=已连接/历史显示, 3=已配置值, 4=其余
  final int priority;

  /// 是否已连接
  final bool connected;

  /// 来源排序：1=本地采集, 2=远程采集, 3=巡检采集, 4=未知/未连接
  final int sourcePriority;

  const _IgnoreDeviceEntry({
    required this.device,
    required this.config,
    required this.priority,
    required this.connected,
    required this.sourcePriority,
  });
}

class IgnoreSettingsPage extends StatefulWidget {
  final MultiCommManager multi;

  /// raw_data_monitor 页面当前缓存中的设备 ID 集合（历史显示判定用）
  final Set<String>? cachedDeviceIds;

  const IgnoreSettingsPage({
    super.key,
    required this.multi,
    this.cachedDeviceIds,
  });

  @override
  State<IgnoreSettingsPage> createState() => _IgnoreSettingsPageState();
}

class _IgnoreSettingsPageState extends State<IgnoreSettingsPage> {
  List<IgnoreConfig> ignoreConfigs = [];
  final Map<int, TextEditingController> ignoreMaxValueControllers = {};
  final Map<int, TextEditingController> ignoreMinValueControllers = {};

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

  int _sourcePriority(int deviceCode) {
    final managers = widget.multi.managers
        .where((m) => m.getConfigDeviceCode() == deviceCode)
        .toList()
      ..sort((a, b) => _sourcePriorityForUsage(a.usage)
          .compareTo(_sourcePriorityForUsage(b.usage)));
    return managers.isEmpty ? 4 : _sourcePriorityForUsage(managers.first.usage);
  }

  /// 判断某 IgnoreConfig 是否已配置了非默认值
  bool _hasConfiguredValue(IgnoreConfig cfg) {
    return cfg.enableMaxIgnore || cfg.enableMinIgnore;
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
      final List<IgnoreConfig> configs = [];

      for (final device in deviceList) {
        final savedConfig = configStorageProvider.listIgnoreConfig.firstWhere(
          (config) => config.deviceCode == device.deviceCode,
          orElse: () => IgnoreConfig(
            deviceCode: device.deviceCode,
            enableMaxIgnore: false,
            maxValue: 0,
            enableMinIgnore: false,
            minValue: 0,
          ),
        );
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
          _showAll = configStorageProvider.ignoreSettingsShowAll;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = '${lang.translate('load_configs_failed_prefix')}: $e';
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

  void _updateIgnoreConfig(
    ConfigStorageProvider configStorageProvider,
    int deviceCode,
    IgnoreConfig newConfig,
  ) {
    final idx = ignoreConfigs.indexWhere((c) => c.deviceCode == deviceCode);
    if (idx >= 0) {
      setState(() => ignoreConfigs[idx] = newConfig);
    } else {
      // 推断设备可能是在配置页打开后才由数据包合并进列表的；
      // 此时 ignoreConfigs 里还没有对应项，需要先补入再保存。
      setState(() => ignoreConfigs.add(newConfig));
    }
    _saveConfigs(configStorageProvider);
  }

  Future<void> _saveConfigs(ConfigStorageProvider configStorageProvider) async {
    try {
      await configStorageProvider.saveIgnoreConfigs(ignoreConfigs);
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${lang.translate('save_failed_prefix')}: $e'),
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
          .saveIgnoreSettingsShowAll(value);
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${lang.translate('save_failed_prefix')}: $e'),
          ),
        );
      }
    }
  }

  /// 构建并排序要展示的设备列表
  List<_IgnoreDeviceEntry> _buildSortedEntries(
    List<DeviceConfig> allDevices,
    Set<int> connectedCodes,
    Set<int> receivingCodes,
    Set<int> receivedCodes,
  ) {
    final entries = <_IgnoreDeviceEntry>[];

    for (final device in allDevices) {
      final isConnected = connectedCodes.contains(device.deviceCode);
      final hasReceivedData =
          _hasReceivedData(device.deviceCode, receivedCodes);

      // 非全量模式：只显示已连接设备和已接收过数据的设备。
      if (!_showAll && !isConnected && !hasReceivedData) {
        continue;
      }

      final config = ignoreConfigs.firstWhere(
        (c) => c.deviceCode == device.deviceCode,
        orElse: () => IgnoreConfig(
          deviceCode: device.deviceCode,
          enableMaxIgnore: false,
          maxValue: 0,
          enableMinIgnore: false,
          minValue: 0,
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

      entries.add(_IgnoreDeviceEntry(
        device: device,
        config: config,
        priority: priority,
        connected: isConnected,
        sourcePriority: _sourcePriority(device.deviceCode),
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
      // 只保留 8px 顶部内边距，让全量开关和搜索框更贴近顶部且与预警设置一致。
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          // 全量显示开关行：预警设置和忽略设置共用同一种纵向布局，
          // 避免一个横向挤在搜索框旁、一个单独成行导致视觉不一致。
          Row(
            children: [
              Text(
                lang.translate('config_page.show_all'),
              ),
              Switch(
                value: _showAll,
                onChanged: _updateShowAll,
              ),
            ],
          ),
          // 搜索框单独占一整行，和预警设置保持一致；长语言文案不会挤压开关。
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

                        // 最大忽略设置
                        Row(
                          children: [
                            Text(lang.translate('enable_max_ignore')),
                            const Spacer(),
                            Switch(
                              value: config.enableMaxIgnore,
                              onChanged: (value) {
                                final updated =
                                    config.copyWith(enableMaxIgnore: value);
                                _updateIgnoreConfig(configStorageProvider,
                                    device.deviceCode, updated);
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
                                  controller: ignoreMaxValueControllers[
                                      device.deviceCode],
                                  decoration: InputDecoration(
                                    labelText: lang
                                        .translate('ignore_max_value_label'),
                                    border: const OutlineInputBorder(),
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
                                    final updated =
                                        config.copyWith(maxValue: doubleValue);
                                    _updateIgnoreConfig(configStorageProvider,
                                        device.deviceCode, updated);
                                  },
                                ),
                              ),
                              const SizedBox(width: 16),
                              const Expanded(flex: 1, child: SizedBox()),
                            ],
                          ),
                        ],

                        const SizedBox(height: 16),

                        // 最小忽略设置
                        Row(
                          children: [
                            Text(lang.translate('enable_min_ignore')),
                            const Spacer(),
                            Switch(
                              value: config.enableMinIgnore,
                              onChanged: (value) {
                                final updated =
                                    config.copyWith(enableMinIgnore: value);
                                _updateIgnoreConfig(configStorageProvider,
                                    device.deviceCode, updated);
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
                                  controller: ignoreMinValueControllers[
                                      device.deviceCode],
                                  decoration: InputDecoration(
                                    labelText: lang
                                        .translate('ignore_min_value_label'),
                                    border: const OutlineInputBorder(),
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
                                    final updated =
                                        config.copyWith(minValue: doubleValue);
                                    _updateIgnoreConfig(configStorageProvider,
                                        device.deviceCode, updated);
                                  },
                                ),
                              ),
                              const SizedBox(width: 16),
                              const Expanded(flex: 1, child: SizedBox()),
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
