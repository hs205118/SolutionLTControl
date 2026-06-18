import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/scan_bluetooth_widget.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/parsers/protocol_parser.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:uuid/uuid.dart';

class LocalConnectionMonitorTab extends StatefulWidget {
  final MultiCommManager multi;

  const LocalConnectionMonitorTab({super.key, required this.multi});

  @override
  State<LocalConnectionMonitorTab> createState() =>
      _LocalConnectionMonitorTabState();
}

class _LocalConnectionMonitorTabState extends State<LocalConnectionMonitorTab> {
  static const _storageKey = 'monitor_board_local_relay_configs';
  static const int _syncBatchSize = 200;
  static const int _maxSyncBackoffSeconds = 300;
  final List<_LocalRelayConfig> _configs = [];
  final ProtocolParser _parser = SimpleProtocolParser();
  StreamSubscription? _connectionSub;
  Timer? _syncTimer;
  bool _loading = true;

  MonitorBoardApi get _api => MonitorBoardApi(GetIt.I<UserProvider>());
  AppDatabase get _database => GetIt.I<AppDatabase>();

  @override
  void initState() {
    super.initState();
    _loadConfigs();
    _connectionSub = widget.multi.connectionDataStream.listen(_handleLocalData);
    _syncTimer =
        Timer.periodic(const Duration(seconds: 3), (_) => _flushSync());
  }

  @override
  void dispose() {
    _connectionSub?.cancel();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _handleLocalData(dynamic event) {
    if (!mounted) return;
    final connectionId = event.connectionId as String;
    final manager = widget.multi.getManagerByConnectionId(connectionId);
    if (manager?.usage != CommManagerUsage.monitorBoardLocal) return;
    final config = _configs.cast<_LocalRelayConfig?>().firstWhere(
          (item) =>
              item?.localReceiving == true &&
              item?.connectionId == connectionId,
          orElse: () => null,
        );
    if (config == null) return;
    final packets = _parser.parseBytes(
      event.bytes as List<int>,
      connectionId: connectionId,
      deviceId: event.deviceId as String,
    );
    if (packets.isEmpty) return;
    setState(() {
      for (final data in packets) {
        final packet = _LocalRelayPacket(data);
        config.history.insert(0, packet);
        config.pendingPayloadHex.add(packet.payloadHex);
        config.totalPackets += 1;
        config.lastValue = _showValue(data);
        config.lastDataTime = data.timestamp;
        unawaited(_persistPacket(config, packet));
      }
    });
  }

  Future<void> _persistPacket(
    _LocalRelayConfig config,
    _LocalRelayPacket packet,
  ) async {
    try {
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      await _database
          .insertMonitorBoardLocalRelayPacket(packet.toDbMap(config.id));
    } catch (e) {
      debugPrint('[MonitorBoardLocal] 持久化本地监听数据失败: $e');
    }
  }

  Future<void> _flushSync() async {
    final user = context.read<UserProvider>();
    // 必须登录且个人中心启用了"数据同步"才能同步
    if (!user.isLoggedIn) return;
    final userConfigProvider = context.read<UserConfigProvider>();
    final syncEnabled = await userConfigProvider.getSyncData();
    if (!syncEnabled) return;
    for (final config in _configs) {
      if (!config.syncToServer) continue;
      // 跳过被阻止同步的设备（如MAC已被其他账号绑定）
      if (config.syncBlocked) continue;
      final now = DateTime.now();
      final nextRetryAt = config.nextSyncRetryAt;
      if (nextRetryAt != null && now.isBefore(nextRetryAt)) {
        continue;
      }
      final packets = await _database.getPendingMonitorBoardLocalRelayPayloads(
        config.id,
      );
      if (packets.isEmpty) {
        // 标记为非同步中状态
        if (config.syncing && mounted) {
          setState(() => config.syncing = false);
        }
        continue;
      }
      final batch = packets.take(_syncBatchSize).toList();
      // 标记同步中
      if (mounted) setState(() => config.syncing = true);
      try {
        await _api.uploadLocalRelayData(
          hardwareId: config.id,
          name: config.name,
          packets: batch,
        );
        await _database.markMonitorBoardLocalRelayPacketsSynced(
          config.id,
          batch,
        );
        if (!mounted) return;
        setState(() {
          config.pendingPayloadHex.removeWhere(batch.contains);
          config.syncing = false;
          config.lastSyncError = null;
          config.syncFailureCount = 0;
          config.nextSyncRetryAt = null;
        });
        await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      } catch (e) {
        await _database.markMonitorBoardLocalRelayPacketsFailed(
          config.id,
          batch,
          e.toString(),
        );
        config.syncFailureCount += 1;
        final backoffSeconds = math.min(
          _maxSyncBackoffSeconds,
          5 * math.pow(2, config.syncFailureCount - 1).toInt(),
        );
        final retryAt = DateTime.now().add(Duration(seconds: backoffSeconds));
        Log.e(
          '[MonitorBoardLocal] 同步本地监听数据失败: config=${config.id}, batch=${batch.length}, pending=${packets.length}, retryAfter=${backoffSeconds}s',
          error: e,
        );
        if (mounted) {
          setState(() {
            config.syncing = false;
            config.nextSyncRetryAt = retryAt;
            config.lastSyncError = '${e.toString()} (${backoffSeconds}s后重试)';
          });
        }
        await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      }
    }
  }

  Future<void> _loadConfigs() async {
    try {
      final rows = await _database.getMonitorBoardLocalRelayConfigs();
      final configs = <_LocalRelayConfig>[];
      for (final row in rows) {
        final config = _LocalRelayConfig.fromDbMap(row);
        final packetRows = await _database.getMonitorBoardLocalRelayPackets(
          config.id,
        );
        config.history
          ..clear()
          ..addAll(packetRows.map(_LocalRelayPacket.fromDbMap));
        config.pendingPayloadHex
          ..clear()
          ..addAll(await _database.getPendingMonitorBoardLocalRelayPayloads(
            config.id,
          ));
        configs.add(config);
      }

      if (configs.isEmpty) {
        configs.addAll(await _loadLegacyConfigs());
        if (configs.isNotEmpty) {
          for (final config in configs) {
            await _database
                .upsertMonitorBoardLocalRelayConfig(config.toDbMap());
          }
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove(_storageKey);
          } catch (_) {}
        }
      }

      if (!mounted) return;
      setState(() {
        _configs
          ..clear()
          ..addAll(configs);
        _loading = false;
      });
    } catch (e) {
      debugPrint('[MonitorBoardLocal] 加载本地监听配置失败，尝试兼容旧配置: $e');
      final configs = await _loadLegacyConfigs();
      if (!mounted) return;
      setState(() {
        _configs
          ..clear()
          ..addAll(configs);
        _loading = false;
      });
    }
  }

  Future<List<_LocalRelayConfig>> _loadLegacyConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    final list = raw == null ? const [] : jsonDecode(raw) as List;
    return list
        .map((e) =>
            _LocalRelayConfig.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<void> _saveConfigs() async {
    for (final config in _configs) {
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// 连接新设备：打开蓝牙扫描页面，选择设备后自动创建或更新配置
  Future<void> _connectNewDevice() async {
    final connectedManager = await Navigator.push<ICommManager>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocalRelayConnectPage(multi: widget.multi),
      ),
    );
    if (connectedManager == null || !mounted) return;
    await _handleDeviceConnection(connectedManager);
  }

  /// 处理设备连接：根据MAC查找或创建设备配置
  Future<void> _handleDeviceConnection(ICommManager manager) async {
    final lang = context.read<DownloadLanguageProvider>();
    final macAddress = manager.getDeviceId();
    final deviceShowName = manager.getShowName();

    // 查找是否已有该MAC的配置
    final existingIndex = _configs.indexWhere((c) => c.id == macAddress);

    if (existingIndex >= 0) {
      // 设备已存在，更新连接信息并移到最前面
      final config = _configs[existingIndex];
      config.connectionId = manager.connectionId;
      config.connectionName = deviceShowName;
      config.connectionMac = macAddress;
      config.localReceiving = false;
      _configs.removeAt(existingIndex);
      _configs.insert(0, config);
      await _saveConfigs();
      setState(() {});
      _snack(lang
          .translate('mb.local.connected_to')
          .replaceAll('{name}', config.name));
    } else {
      // 新设备，使用MAC作为deviceId创建配置
      final config = _LocalRelayConfig(
        id: macAddress,
        name: deviceShowName,
        syncToServer: false,
        createdAt: DateTime.now(),
        connectionId: manager.connectionId,
        connectionName: deviceShowName,
        connectionMac: macAddress,
        nameConfigured: false, // 还没有用户设置名字
      );
      _configs.insert(0, config);
      await _saveConfigs();
      setState(() {});
      _snack(lang
          .translate('mb.local.connected_need_start')
          .replaceAll('{name}', deviceShowName));
    }
  }

  /// 提示用户设置设备名称
  Future<bool> _promptSetDeviceName(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    final user = context.read<UserProvider>();
    final nameCtrl = TextEditingController(text: config.name);
    var syncToServer = config.syncToServer;
    String? conflictError;

    final result = await showDialog<_SetDeviceNameResult>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(lang.translate('mb.local.set_device_name')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                      labelText: lang.translate('mb.local.device_name')),
                  autofocus: true,
                ),
                if (config.connectionMac != null) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    lang
                        .translate('mb.local.device_id_mac')
                        .replaceAll('{mac}', config.connectionMac!),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: syncToServer,
                  title: Text(lang.translate('mb.local.sync_to_server')),
                  subtitle: Text(user.isLoggedIn
                      ? lang.translate('mb.local.sync_desc')
                      : lang.translate('mb.local.sync_need_login')),
                  onChanged: user.isLoggedIn
                      ? (value) => setDialogState(() {
                            syncToServer = value;
                            conflictError = null;
                          })
                      : null,
                ),
                if (conflictError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      conflictError!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                _SetDeviceNameResult(
                  name: nameCtrl.text.trim(),
                  syncToServer: syncToServer,
                ),
              ),
              child: Text(lang.translate('common.confirm')),
            ),
          ],
        ),
      ),
    );
    if (result == null) return false;

    final name = result.name;
    if (name.isEmpty) {
      _snack(lang.translate('mb.local.enter_device_name'));
      return false;
    }

    config.name = name;
    config.nameConfigured = true;
    config.syncToServer = user.isLoggedIn && result.syncToServer;

    // 如果开启了同步，尝试向服务器注册
    if (config.syncToServer) {
      try {
        await _api.upsertLocalRelay(
            hardwareId: config.connectionMac ?? config.id, name: config.name);
        config.syncBlocked = false;
        config.syncBlockedReason = null;
        _snack(lang.translate('mb.local.sync_activate_hint'));
      } catch (e) {
        final errMsg = e.toString();
        if (errMsg.contains('bound') ||
            errMsg.contains('绑定') ||
            errMsg.contains('冲突')) {
          // MAC已被其他账号绑定
          config.syncBlocked = true;
          config.syncBlockedReason =
              lang.translate('mb.local.device_bound_other');
          config.syncToServer = false;
          _snack(config.syncBlockedReason!);
        } else {
          _snack(lang
              .translate('mb.local.server_sync_create_failed')
              .replaceAll('{error}', e.toString()));
          config.syncToServer = false;
        }
      }
    }
    await _saveConfigs();
    setState(() {});
    return true;
  }

  Future<void> _editConfig(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    final user = context.read<UserProvider>();
    final nameCtrl = TextEditingController(text: config.name);
    var syncToServer = config.syncToServer;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(lang.translate('mb.local.edit_config')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                    labelText: lang.translate('mb.local.config_name')),
              ),
              const SizedBox(height: 8),
              SelectableText(lang
                  .translate('mb.local.unique_id')
                  .replaceAll('{id}', config.id)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: syncToServer,
                title: Text(lang.translate('mb.local.sync_to_server')),
                subtitle: Text(user.isLoggedIn
                    ? lang.translate('mb.local.sync_desc')
                    : lang.translate('mb.local.sync_need_login_edit')),
                onChanged: user.isLoggedIn
                    ? (value) => setDialogState(() => syncToServer = value)
                    : null,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('common.save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack(lang.translate('mb.local.enter_config_name'));
      return;
    }
    if (syncToServer) {
      try {
        await _api.upsertLocalRelay(hardwareId: config.id, name: name);
        _snack(lang.translate('mb.local.sync_activate_hint'));
      } catch (e) {
        _snack(lang
            .translate('mb.local.server_sync_config_failed')
            .replaceAll('{error}', e.toString()));
        return;
      }
    }
    setState(() {
      config.name = name;
      config.syncToServer = user.isLoggedIn && syncToServer;
    });
    await _saveConfigs();
  }

  Future<void> _deleteConfig(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('mb.local.delete_config_title')),
        content: Text(lang
            .translate('mb.local.delete_config_content')
            .replaceAll('{name}', config.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(lang.translate('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(lang.translate('common.delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _configs.removeWhere((e) => e.id == config.id));
    await _database.deleteMonitorBoardLocalRelayConfig(config.id);
    await _saveConfigs();
  }

  Future<void> _openConnectPage(_LocalRelayConfig config) async {
    final beforeIds = widget.multi
        .getManagerNotDisconnect()
        .map((manager) => manager.connectionId)
        .toSet();
    final connectedManager = await Navigator.push<ICommManager>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocalRelayConnectPage(multi: widget.multi),
      ),
    );
    if (!mounted) return;
    final manager = connectedManager ??
        widget.multi.getManagerNotDisconnect().cast<ICommManager?>().firstWhere(
              (manager) =>
                  manager != null &&
                  manager.usage == CommManagerUsage.monitorBoardLocal &&
                  !beforeIds.contains(manager.connectionId),
              orElse: () => null,
            );
    if (manager == null) return;
    final lang = context.read<DownloadLanguageProvider>();
    if (manager.usage != CommManagerUsage.monitorBoardLocal) {
      _snack(lang.translate('mb.local.select_dedicated_device'));
      return;
    }
    try {
      setState(() {
        config.connectionId = manager.connectionId;
        config.connectionName = manager.getShowName();
        config.localReceiving = false;
      });
      await _saveConfigs();
    } catch (e) {
      _snack(lang
          .translate('mb.local.connect_success_save_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _disconnectConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    if (manager == null) return;
    try {
      await widget.multi.disconnectManager(manager);
      setState(() {
        config.connectionId = null;
        config.connectionName = null;
        config.localReceiving = false;
      });
      await _saveConfigs();
    } catch (e) {
      if (!mounted) return;
      final lang = context.read<DownloadLanguageProvider>();
      _snack('${lang.translate('scan.disconnect_failed_prefix')}$e');
    }
  }

  Future<void> _resumeConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    if (manager == null ||
        manager.status == CommStatus.disconnectedAfterConnected) {
      await _openConnectPage(config);
      return;
    }
    // 检查设备名称是否已配置，如果未配置则提示用户设置
    if (!config.nameConfigured) {
      final nameSet = await _promptSetDeviceName(config);
      if (!nameSet) return; // 用户取消
    }
    try {
      if (manager.status == CommStatus.disconnectByRemote) {
        await widget.multi.restartManager(manager);
      }
      if (manager.recvStatus == CommDataRecvStatus.stopped) {
        await manager.resumeReceivingData();
      } else {
        await manager.startReceivingData();
      }
      setState(() => config.localReceiving = true);
      await _saveConfigs();
    } catch (e) {
      if (!mounted) return;
      final lang = context.read<DownloadLanguageProvider>();
      _snack(lang
          .translate('mb.local.reconnect_or_start_recv_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _stopConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    if (manager != null) {
      await manager.pauseReceivingData();
    }
    setState(() => config.localReceiving = false);
    await _saveConfigs();
  }

  ICommManager? _managerForConfig(_LocalRelayConfig config) {
    final connectionId = config.connectionId;
    if (connectionId == null || connectionId.isEmpty) return null;
    final manager = widget.multi.getManagerByConnectionId(connectionId);
    if (manager?.usage != CommManagerUsage.monitorBoardLocal) return null;
    return manager;
  }

  Future<void> _openConfig(_LocalRelayConfig config) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _LocalRelayDetailPage(config: config, multi: widget.multi),
      ),
    );
    await _saveConfigs();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final lang = context.watch<DownloadLanguageProvider>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _connectNewDevice,
                icon: const Icon(Icons.bluetooth_searching),
                label: Text(lang.translate('mb.local.connect_device')),
              ),
              OutlinedButton.icon(
                onPressed: _loadConfigs,
                icon: const Icon(Icons.refresh),
                label: Text(lang.translate('refresh')),
              ),
              Text(
                user.isLoggedIn
                    ? lang.translate('mb.local.logged_in_can_sync')
                    : lang.translate('mb.local.not_logged_in_local_only'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _configs.isEmpty
                  ? ListView(children: [
                      SizedBox(
                        height: 220,
                        child: Center(
                            child: Text(lang
                                .translate('mb.local.no_config_create_first'))),
                      )
                    ])
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _configs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final config = _configs[index];
                        return _LocalRelayConfigCard(
                          config: config,
                          manager: _managerForConfig(config),
                          onTap: () => _openConfig(config),
                          onConnect: () => _openConnectPage(config),
                          onDisconnect: () => _disconnectConfig(config),
                          onResume: () => _resumeConfig(config),
                          onStop: () => _stopConfig(config),
                          onEdit: () => _editConfig(config),
                          onDelete: () => _deleteConfig(config),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _LocalRelayDetailPage extends StatefulWidget {
  final _LocalRelayConfig config;
  final MultiCommManager multi;

  const _LocalRelayDetailPage({required this.config, required this.multi});

  @override
  State<_LocalRelayDetailPage> createState() => _LocalRelayDetailPageState();
}

class _LocalRelayDetailPageState extends State<_LocalRelayDetailPage> {
  String? _selectedConnectionId;
  String? _syncError;

  @override
  void initState() {
    super.initState();
    _selectedConnectionId = widget.config.connectionId;
  }

  Future<void> _chooseDevice(ICommManager manager) async {
    if (mounted) {
      setState(() {
        _selectedConnectionId = manager.connectionId;
        widget.config.connectionId = manager.connectionId;
        widget.config.connectionName = manager.getShowName();
        widget.config.localReceiving = false;
      });
    }
  }

  Future<void> _disconnectDevice(ICommManager? manager) async {
    if (manager == null) return;
    try {
      await widget.multi.disconnectManager(manager);
      if (mounted) {
        setState(() {
          _selectedConnectionId = null;
          widget.config.connectionId = null;
          widget.config.connectionName = null;
          widget.config.localReceiving = false;
          _syncError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        setState(() => _syncError =
            '${lang.translate('scan.disconnect_failed_prefix')}$e');
      }
    }
  }

  Future<void> _pauseReceiving(ICommManager? manager) async {
    if (manager == null) return;
    await manager.pauseReceivingData();
    if (mounted) setState(() => widget.config.localReceiving = false);
  }

  Future<void> _resumeReceiving(ICommManager? manager) async {
    if (manager == null) return;
    try {
      if (manager.status == CommStatus.disconnectByRemote) {
        await widget.multi.restartManager(manager);
      }
      if (manager.recvStatus == CommDataRecvStatus.stopped) {
        await manager.resumeReceivingData();
      } else {
        await manager.startReceivingData();
      }
      if (mounted) setState(() => widget.config.localReceiving = true);
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        setState(() => _syncError = lang
            .translate('mb.local.reconnect_or_start_recv_failed')
            .replaceAll('{error}', e.toString()));
      }
    }
  }

  ICommManager? _resolveCurrentManager(List<ICommManager> managers) {
    if (_selectedConnectionId != null) {
      final selected =
          widget.multi.getManagerByConnectionId(_selectedConnectionId!);
      if (selected != null &&
          selected.status != CommStatus.disconnectedAfterConnected) {
        return selected;
      }
    }
    if (managers.isEmpty) return null;
    final manager = managers.first;
    WidgetsBinding.instance.addPostFrameCallback((_) => _chooseDevice(manager));
    return manager;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final user = context.watch<UserProvider>();
    final managers = widget.multi
        .getManagerNotDisconnect()
        .where((manager) => manager.usage == CommManagerUsage.monitorBoardLocal)
        .toList();
    final selectedManager = _resolveCurrentManager(managers);
    final connected = selectedManager != null &&
        selectedManager.status == CommStatus.connected;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.config.name),
        actions: [
          IconButton(
              onPressed: () => setState(() {}),
              icon: const Icon(Icons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => setState(() {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _LocalRelaySummaryCard(
              config: widget.config,
              selectedName: selectedManager?.getShowName(),
              connected: connected,
              receiving: widget.config.localReceiving,
              pendingCount: widget.config.pendingPayloadHex.length,
              syncing: widget.config.syncing,
              syncError: _syncError,
              canSync: user.isLoggedIn,
            ),
            const SizedBox(height: 12),
            _ConnectedDeviceCard(
              manager: selectedManager,
              onDisconnect: () => _disconnectDevice(selectedManager),
              onPause: () => _pauseReceiving(selectedManager),
              onResume: () => _resumeReceiving(selectedManager),
            ),
            const SizedBox(height: 16),
            Text(lang.translate('mb.local.history_chart'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SizedBox(
              height: 220,
              child: CustomPaint(
                painter: _LocalMonitorChartPainter(widget.config.history),
                size: Size.infinite,
              ),
            ),
            const SizedBox(height: 16),
            Text(lang.translate('mb.local.history_records'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (widget.config.history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(connected
                      ? lang.translate('mb.local.connected_waiting_data')
                      : lang.translate('mb.local.not_connected')),
                ),
              )
            else
              ...widget.config.history.map((item) => ListTile(
                    dense: true,
                    title: Text(_showValue(item.data)),
                    subtitle: Text(
                      '${item.data.timestamp.toIso8601String()}  设备码:${item.data.mtypeCode}  单位:${item.data.dtypeCode}',
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}

class _ConnectedDeviceCard extends StatelessWidget {
  final ICommManager? manager;
  final VoidCallback onDisconnect;
  final VoidCallback onPause;
  final VoidCallback onResume;

  const _ConnectedDeviceCard({
    required this.manager,
    required this.onDisconnect,
    required this.onPause,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final connected = manager?.status == CommStatus.connected;
    final disconnectedByRemote =
        manager?.status == CommStatus.disconnectByRemote;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: connected ? Colors.green : Colors.grey,
                  child: Icon(
                    connected
                        ? Icons.bluetooth_connected
                        : Icons.bluetooth_disabled,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          manager?.getShowName() ??
                              lang.translate('mb.local.not_connected'),
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                          '${lang.translate('mb.local.connection_status')}: ${_commStatusText(manager?.status, lang)}'),
                      Text(
                          '${lang.translate('mb.local.recv_status')}: ${_recvStatusText(manager?.recvStatus, lang)}'),
                      if (manager != null)
                        Text(lang
                            .translate('mb.local.connection_id')
                            .replaceAll('{id}', manager!.connectionId)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (connected)
                  OutlinedButton.icon(
                    onPressed: onDisconnect,
                    icon: const Icon(Icons.link_off, color: Colors.red),
                    label: Text(lang.translate('mb.local.disconnect'),
                        style: const TextStyle(color: Colors.red)),
                  )
                else if (disconnectedByRemote)
                  OutlinedButton.icon(
                    onPressed: onResume,
                    icon: const Icon(Icons.link),
                    label: Text(lang.translate('mb.local.reconnect')),
                  ),
                if (connected) ...[
                  const SizedBox(width: 8),
                  if (manager?.recvStatus == CommDataRecvStatus.recving)
                    OutlinedButton.icon(
                      onPressed: onPause,
                      icon: const Icon(Icons.pause),
                      label: Text(lang.translate('mb.local.pause_receiving')),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: onResume,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(lang.translate('mb.local.start_receiving')),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalRelayConnectPage extends StatelessWidget {
  final MultiCommManager multi;

  const _LocalRelayConnectPage({required this.multi});

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('mb.local.connect_collect_device')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(lang.translate('common.ok')),
          ),
        ],
      ),
      body: ScanBluetoothWidget(
        multi: multi,
        showConnectedDevices: false,
        managerUsage: CommManagerUsage.monitorBoardLocal,
        onConnected: (manager) => Navigator.pop(context, manager),
      ),
    );
  }
}

class _LocalRelayConfigCard extends StatelessWidget {
  final _LocalRelayConfig config;
  final ICommManager? manager;
  final VoidCallback onTap;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _LocalRelayConfigCard({
    required this.config,
    required this.manager,
    required this.onTap,
    required this.onConnect,
    required this.onDisconnect,
    required this.onResume,
    required this.onStop,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final online = manager?.status == CommStatus.connected;
    final statusColor = online ? Colors.green : Colors.grey;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: statusColor,
                    child: Icon(
                      online ? Icons.sensors : Icons.sensors_off,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          config.name,
                          softWrap: true,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lang.translate('mb.local.collect_device').replaceAll(
                              '{name}',
                              manager?.getShowName() ??
                                  config.connectionName ??
                                  '-'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<String>(
                    tooltip: lang.translate('mb.local.config_operations'),
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                          value: 'edit',
                          child: Text(
                              lang.translate('mb.local.edit_config_menu'))),
                      PopupMenuItem(
                          value: 'delete',
                          child: Text(
                              lang.translate('mb.local.delete_config_menu'))),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 同步状态指示（需求1：可视化显示是否正在与服务器同步）
              if (config.syncToServer) ...[
                _buildSyncIndicator(config, lang),
                const SizedBox(height: 8),
              ],
              // 按钮行：连接状态图标 + 合并后的连接控制按钮 + 接收控制按钮（需求2/3/4）
              Row(
                children: [
                  if (manager != null) ...[
                    // 蓝牙连接状态图标（需求3：显眼的图标方式）
                    _buildBtStatusIcon(manager!, lang),
                    const SizedBox(width: 8),
                  ],
                  // 合并后的连接/断开/重新连接按钮（需求2）
                  if (manager == null)
                    FilledButton.icon(
                      onPressed: onConnect,
                      icon: const Icon(Icons.bluetooth_searching),
                      label: Text(lang.translate('mb.local.connect_device')),
                    )
                  else if (online &&
                      manager?.recvStatus == CommDataRecvStatus.recving)
                    OutlinedButton.icon(
                      onPressed: onDisconnect,
                      icon: const Icon(Icons.link_off, color: Colors.red),
                      label: Text(lang.translate('mb.local.disconnect'),
                          style: const TextStyle(color: Colors.red)),
                    )
                  else if (online)
                    OutlinedButton.icon(
                      onPressed: onDisconnect,
                      icon: const Icon(Icons.link_off, color: Colors.red),
                      label: Text(lang.translate('mb.local.disconnect'),
                          style: const TextStyle(color: Colors.red)),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: onResume,
                      icon: const Icon(Icons.link),
                      label: Text(lang.translate('mb.local.reconnect')),
                    ),
                  // 开始/停止接收（需求4：与断开按钮同行）
                  if (manager != null) ...[
                    const SizedBox(width: 8),
                    if (!config.localReceiving)
                      OutlinedButton.icon(
                        onPressed: onResume,
                        icon: const Icon(Icons.play_arrow),
                        label: Text(lang.translate('mb.local.start_receiving')),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: onStop,
                        icon: const Icon(Icons.stop),
                        label: Text(lang.translate('mb.local.stop_receiving')),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              _MetricGrid(
                items: [
                  _MetricItem(lang.translate('mb.local.realtime_value'),
                      config.lastValue ?? '-',
                      emphasized: true),
                  _MetricItem(lang.translate('mb.local.packages'),
                      '${config.totalPackets}',
                      emphasized: true),
                  _MetricItem(lang.translate('mb.local.connection_status'),
                      _commStatusText(manager?.status, lang)),
                  _MetricItem(
                      lang.translate('mb.local.receiving_label'),
                      config.localReceiving
                          ? lang.translate('recv_status.receiving')
                          : lang.translate('recv_status.paused')),
                  _MetricItem(lang.translate('mb.local.sync_server_label'),
                      _syncStatusText(config, lang)),
                  _MetricItem(lang.translate('mb.local.recent'),
                      _formatDateTime(config.lastDataTime),
                      compact: true),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                lang
                    .translate('mb.local.unique_id')
                    .replaceAll('{id}', config.id),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建同步状态指示器（需求1：可视化同步状态）
  Widget _buildSyncIndicator(
      _LocalRelayConfig config, DownloadLanguageProvider lang) {
    if (config.syncing) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              lang
                  .translate('mb.local.syncing_with_count')
                  .replaceAll('{count}', '${config.pendingPayloadHex.length}'),
              style: const TextStyle(color: Colors.blue, fontSize: 12),
            ),
          ],
        ),
      );
    }
    if (config.lastSyncError != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sync_problem, size: 16, color: Colors.red),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                lang.translate('mb.local.sync_failed'),
                style: const TextStyle(color: Colors.red, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    if (config.pendingPayloadHex.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_upload_outlined,
                size: 16, color: Colors.orange),
            const SizedBox(width: 8),
            Text(
              lang
                  .translate('mb.local.pending_sync_items')
                  .replaceAll('{count}', '${config.pendingPayloadHex.length}'),
              style: const TextStyle(color: Colors.orange, fontSize: 12),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_done, size: 16, color: Colors.green),
          const SizedBox(width: 8),
          Text(
            lang.translate('mb.local.synced'),
            style: const TextStyle(color: Colors.green, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// 构建蓝牙连接状态图标（需求3：显眼图标）
  Widget _buildBtStatusIcon(
      ICommManager manager, DownloadLanguageProvider lang) {
    final status = manager.status;
    Color color;
    IconData icon;
    switch (status) {
      case CommStatus.connected:
        color = Colors.green;
        icon = Icons.bluetooth_connected;
        break;
      case CommStatus.disconnectByRemote:
        color = Colors.red;
        icon = Icons.bluetooth_disabled;
        break;
      case CommStatus.disconnectedAfterConnected:
        color = Colors.orange;
        icon = Icons.bluetooth_disabled;
        break;
    }
    return Tooltip(
      message:
          '${lang.translate('mb.local.bluetooth')}: ${_commStatusText(status, lang)}',
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 2),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}

class _LocalRelaySummaryCard extends StatelessWidget {
  final _LocalRelayConfig config;
  final String? selectedName;
  final bool connected;
  final bool receiving;
  final int pendingCount;
  final bool syncing;
  final String? syncError;
  final bool canSync;

  const _LocalRelaySummaryCard({
    required this.config,
    required this.selectedName,
    required this.connected,
    required this.receiving,
    required this.pendingCount,
    required this.syncing,
    required this.syncError,
    required this.canSync,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(lang.translate('mb.local.realtime_data'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _MetricGrid(
              items: [
                _MetricItem(lang.translate('mb.local.current_value'),
                    config.lastValue ?? '-',
                    emphasized: true),
                _MetricItem(lang.translate('mb.local.total_packets'),
                    '${config.totalPackets}',
                    emphasized: true),
                _MetricItem(
                    lang.translate('mb.local.online_status'),
                    connected
                        ? lang.translate('mb.local.online')
                        : lang.translate('mb.local.offline')),
                _MetricItem(
                    lang.translate('mb.local.receiving_status'),
                    receiving
                        ? lang.translate('recv_status.receiving')
                        : lang.translate('recv_status.paused')),
                _MetricItem(lang.translate('mb.local.sync_server_label'),
                    _syncStatusText(config, lang)),
                _MetricItem(lang.translate('mb.local.pending_sync_count'),
                    '$pendingCount'),
                _MetricItem(lang.translate('mb.local.last_data_time'),
                    _formatDateTime(config.lastDataTime),
                    compact: true),
                _MetricItem(lang.translate('mb.local.current_collect_device'),
                    selectedName ?? lang.translate('mb.local.not_selected')),
              ],
            ),
            const SizedBox(height: 8),
            Text(lang
                .translate('mb.local.local_config_id')
                .replaceAll('{id}', config.id)),
            if (config.syncToServer && syncing)
              Text(lang.translate('mb.local.sync_status_syncing'),
                  style: const TextStyle(color: Colors.blue)),
            if (config.syncToServer && !syncing && pendingCount > 0)
              Text(
                  lang
                      .translate('mb.local.pending_sync_count_label')
                      .replaceAll('{count}', '$pendingCount'),
                  style: const TextStyle(color: Colors.orange)),
            if (config.syncToServer && !canSync)
              Text(lang.translate('mb.local.not_logged_no_submit'),
                  style: const TextStyle(color: Colors.orange)),
            if (syncError != null)
              Text(syncError!, style: const TextStyle(color: Colors.red)),
            if (config.lastSyncError != null && syncError == null)
              Text(
                  lang
                      .translate('mb.local.sync_error')
                      .replaceAll('{error}', config.lastSyncError ?? ''),
                  style: const TextStyle(color: Colors.red, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _LocalRelayConfig {
  final String id;
  String name;
  bool syncToServer;
  final DateTime createdAt;
  int totalPackets;
  String? lastValue;
  DateTime? lastDataTime;
  String? connectionId;
  String? connectionName;
  bool localReceiving;

  /// 设备名称是否已由用户手动配置
  bool nameConfigured;

  /// 是否正在执行服务器同步（用于UI状态指示）
  bool syncing;

  /// 最后一次同步失败的错误信息
  String? lastSyncError;

  /// 连续同步失败次数（运行期状态，用于指数退避）
  int syncFailureCount;

  /// 下次允许自动重试的时间（运行期状态）
  DateTime? nextSyncRetryAt;

  /// 同步被服务器阻止（如MAC已被其他账号绑定）
  bool syncBlocked;

  /// 同步被阻止的原因说明
  String? syncBlockedReason;

  /// 蓝牙连接时使用的设备MAC地址（作为设备唯一标识）
  String? connectionMac;
  final List<_LocalRelayPacket> history;
  final List<String> pendingPayloadHex;

  _LocalRelayConfig({
    required this.id,
    required this.name,
    required this.syncToServer,
    required this.createdAt,
    this.totalPackets = 0,
    this.lastValue,
    this.lastDataTime,
    this.connectionId,
    this.connectionName,
    this.localReceiving = false,
    this.nameConfigured = true,
    this.syncBlocked = false,
    this.syncBlockedReason,
    this.connectionMac,
    List<_LocalRelayPacket>? history,
    List<String>? pendingPayloadHex,
  })  : syncing = false,
        lastSyncError = null,
        syncFailureCount = 0,
        nextSyncRetryAt = null,
        history = history ?? [],
        pendingPayloadHex = pendingPayloadHex ?? [];

  factory _LocalRelayConfig.fromDbMap(Map<String, dynamic> map) {
    return _LocalRelayConfig(
      id: map['id']?.toString() ?? 'local-relay-${const Uuid().v4()}',
      name: map['name']?.toString() ?? '本地中转',
      syncToServer: map['syncToServer'] == 1 || map['syncToServer'] == true,
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      totalPackets: _safeInt(map['totalPackets']),
      lastValue: map['lastValue']?.toString(),
      lastDataTime: DateTime.tryParse(map['lastDataTime']?.toString() ?? ''),
      connectionId: map['connectionId']?.toString(),
      connectionName: map['connectionName']?.toString(),
      localReceiving:
          map['localReceiving'] == 1 || map['localReceiving'] == true,
      nameConfigured: map['nameConfigured'] == 1 ||
          map['nameConfigured'] == true ||
          map['nameConfigured'] == null,
      syncBlocked: map['syncBlocked'] == 1 || map['syncBlocked'] == true,
      syncBlockedReason: map['syncBlockedReason']?.toString(),
      connectionMac: map['connectionMac']?.toString(),
    );
  }

  factory _LocalRelayConfig.fromJson(Map<String, dynamic> json) {
    return _LocalRelayConfig(
      id: json['id'] as String,
      name: json['name'] as String? ?? '本地中转',
      syncToServer: json['syncToServer'] == true,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      totalPackets: json['totalPackets'] as int? ?? 0,
      lastValue: json['lastValue'] as String?,
      lastDataTime: DateTime.tryParse(json['lastDataTime']?.toString() ?? ''),
      connectionId: json['connectionId'] as String?,
      connectionName: json['connectionName'] as String?,
      localReceiving: json['localReceiving'] == true,
      nameConfigured: json['nameConfigured'] ?? true,
      syncBlocked: json['syncBlocked'] ?? false,
      syncBlockedReason: json['syncBlockedReason'] as String?,
      connectionMac: json['connectionMac'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'syncToServer': syncToServer,
        'createdAt': createdAt.toIso8601String(),
        'totalPackets': totalPackets,
        'lastValue': lastValue,
        'lastDataTime': lastDataTime?.toIso8601String(),
        'connectionId': connectionId,
        'connectionName': connectionName,
        'localReceiving': localReceiving,
        'nameConfigured': nameConfigured,
        'syncBlocked': syncBlocked,
        'syncBlockedReason': syncBlockedReason,
        'connectionMac': connectionMac,
      };
  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'serverDeviceId': null,
        'syncToServer': syncToServer ? 1 : 0,
        'createdAt': createdAt.toIso8601String(),
        'connectionName': connectionName,
        'relayType': connectionMac != null ? 'ble_direct' : 'local_virtual',
        'totalPackets': totalPackets,
        'lastValue': lastValue,
        'lastDataTime': lastDataTime?.toIso8601String(),
        'connectionId': connectionId,
        'localReceiving': localReceiving ? 1 : 0,
        'nameConfigured': nameConfigured ? 1 : 0,
        'syncBlocked': syncBlocked ? 1 : 0,
        'syncBlockedReason': syncBlockedReason,
        'connectionMac': connectionMac,
      };
}

class _SetDeviceNameResult {
  final String name;
  final bool syncToServer;

  const _SetDeviceNameResult({
    required this.name,
    required this.syncToServer,
  });
}

class _MetricItem {
  final String label;
  final String value;
  final bool emphasized;
  final bool compact;

  const _MetricItem(
    this.label,
    this.value, {
    this.emphasized = false,
    this.compact = false,
  });
}

class _MetricGrid extends StatelessWidget {
  final List<_MetricItem> items;

  const _MetricGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 520 ? 3 : 2;
        const spacing = 8.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map(
                (item) => SizedBox(
                  width: itemWidth,
                  child: Container(
                    height: 64,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            colorScheme.outlineVariant.withValues(alpha: 0.8),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.value,
                          maxLines: item.compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: (item.compact
                                  ? Theme.of(context).textTheme.bodySmall
                                  : Theme.of(context).textTheme.bodyMedium)
                              ?.copyWith(
                            fontSize: item.compact ? 11 : null,
                            fontWeight: item.emphasized
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _LocalRelayPacket {
  final ParsedData data;
  final String? storedPayloadHex;

  _LocalRelayPacket(this.data, {this.storedPayloadHex});

  factory _LocalRelayPacket.fromDbMap(Map<String, dynamic> map) {
    final measuredAt = DateTime.tryParse(map['measuredAt']?.toString() ?? '') ??
        DateTime.now();
    final parsedValue = _safeDouble(map['parsedValue']);
    final decimalPlaces = _safeInt(map['decimalPlaces']);
    final data = ParsedData(
      deviceId: '',
      connectionId: '',
      mtypeCode: _safeInt(map['deviceCode']),
      dtypeCode: _safeInt(map['unitCode']),
      dValue: parsedValue,
      strValue: map['showValue']?.toString() ??
          parsedValue.toStringAsFixed(decimalPlaces),
      nDecimalPlaces: decimalPlaces,
      timestamp: measuredAt,
    );
    return _LocalRelayPacket(
      data,
      storedPayloadHex: map['rawPayloadHex']?.toString(),
    );
  }

  Map<String, dynamic> toDbMap(String configId) => {
        'id':
            '${configId}_${payloadHex}_${data.timestamp.microsecondsSinceEpoch}',
        'configId': configId,
        'rawPayloadHex': payloadHex,
        'parsedValue': data.dValue,
        'showValue': _showValue(data),
        'deviceCode': data.mtypeCode,
        'unitCode': data.dtypeCode,
        'decimalPlaces': data.nDecimalPlaces,
        'measuredAt': data.timestamp.toIso8601String(),
        'syncStatus': 'pending',
        'retryCount': 0,
        'lastError': null,
      };

  String get payloadHex {
    if (storedPayloadHex != null && storedPayloadHex!.isNotEmpty) {
      return storedPayloadHex!;
    }
    final value = (data.dValue * _pow10(data.nDecimalPlaces)).round();
    final digits = value.toString().padLeft(5, '0');
    final bytes = <int>[
      0x10,
      0x08,
      data.mtypeCode,
      data.dtypeCode,
      ...digits.split('').map((e) => e == '0' ? 0x0A : int.parse(e)),
      data.nDecimalPlaces,
    ];
    final checksum =
        bytes.skip(1).fold<int>(0, (sum, byte) => (sum + byte) & 0xFF);
    bytes.add(checksum);
    return bytes
        .map((e) => e.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
  }
}

class _LocalMonitorChartPainter extends CustomPainter {
  final List<_LocalRelayPacket> packets;

  _LocalMonitorChartPainter(this.packets);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFFF8FAFC);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      bg,
    );
    final grid = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final points = packets.reversed.take(200).toList();
    if (points.length < 2) return;
    final values = points.map((p) => p.data.dValue).toList();
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final range = maxValue == minValue ? 1 : maxValue - minValue;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height -
          ((values[i] - minValue) / range * (size.height - 24) + 12);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final line = Paint()
      ..color = Colors.blue
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _LocalMonitorChartPainter oldDelegate) =>
      oldDelegate.packets != packets;
}

String _showValue(ParsedData data) {
  final unit = data.unitName.isEmpty ? '' : ' ${data.unitName}';
  return '${data.strValue}$unit';
}

String _formatDateTime(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}:${twoDigits(local.second)}';
}

String _recvStatusText(
    CommDataRecvStatus? status, DownloadLanguageProvider lang) {
  return switch (status) {
    CommDataRecvStatus.recving => lang.translate('recv_status.receiving'),
    CommDataRecvStatus.stopped => lang.translate('recv_status.paused'),
    CommDataRecvStatus.waitStart => lang.translate('recv_status.wait_start'),
    _ => lang.translate('mb.local.not_connected'),
  };
}

String _commStatusText(CommStatus? status, DownloadLanguageProvider lang) {
  return switch (status) {
    CommStatus.connected => lang.translate('status.connected'),
    CommStatus.disconnectByRemote =>
      lang.translate('status.disconnected_by_remote'),
    CommStatus.disconnectedAfterConnected =>
      lang.translate('status.disconnected'),
    _ => lang.translate('mb.local.not_connected'),
  };
}

/// 获取同步服务器状态的文字描述
String _syncStatusText(
    _LocalRelayConfig config, DownloadLanguageProvider lang) {
  if (!config.syncToServer) return lang.translate('mb.local.stop_recv_status');
  if (config.syncing) return lang.translate('mb.local.syncing');
  if (config.lastSyncError != null) {
    return lang.translate('mb.local.sync_failed');
  }
  if (config.pendingPayloadHex.isNotEmpty) {
    return lang
        .translate('mb.local.pending_sync')
        .replaceAll('{count}', '${config.pendingPayloadHex.length}');
  }
  return lang.translate('mb.local.synced');
}

double _safeDouble(dynamic value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int _safeInt(dynamic value) {
  if (value is int) return value;
  if (value is double) return value.round();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

int _pow10(int n) {
  var result = 1;
  for (var i = 0; i < n; i++) {
    result *= 10;
  }
  return result;
}
