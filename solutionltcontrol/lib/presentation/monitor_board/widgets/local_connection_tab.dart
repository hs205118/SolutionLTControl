import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/scan_bluetooth_widget.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';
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
  final List<_LocalRelayConfig> _configs = [];
  bool _loading = true;

  MonitorBoardApi get _api => MonitorBoardApi(GetIt.I<UserProvider>());

  @override
  void initState() {
    super.initState();
    _loadConfigs();
  }

  Future<void> _loadConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    final list = raw == null ? const [] : jsonDecode(raw) as List;
    if (!mounted) return;
    setState(() {
      _configs
        ..clear()
        ..addAll(list.map((e) =>
            _LocalRelayConfig.fromJson((e as Map).cast<String, dynamic>())));
      _loading = false;
    });
  }

  Future<void> _saveConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_configs.map((e) => e.toJson()).toList()),
    );
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _createConfig() async {
    final user = context.read<UserProvider>();
    final nameCtrl = TextEditingController(text: '本地中转 ${_configs.length + 1}');
    var syncToServer = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('创建本地连接配置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '配置名称'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: syncToServer,
                title: const Text('同步数据到服务器'),
                subtitle: Text(
                    user.isLoggedIn ? '开启后此配置接收的数据每3秒提交一次' : '需要先登录才能开启服务器同步'),
                onChanged: user.isLoggedIn
                    ? (value) => setDialogState(() => syncToServer = value)
                    : null,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('创建'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack('请输入配置名称');
      return;
    }
    final config = _LocalRelayConfig(
      id: 'local-relay-${const Uuid().v4()}',
      name: name,
      syncToServer: user.isLoggedIn && syncToServer,
      createdAt: DateTime.now(),
    );
    if (config.syncToServer) {
      try {
        await _api.upsertLocalRelay(hardwareId: config.id, name: config.name);
      } catch (e) {
        _snack('服务器同步配置创建失败，已保存为本地配置: $e');
        config.syncToServer = false;
      }
    }
    setState(() => _configs.insert(0, config));
    await _saveConfigs();
  }

  Future<void> _editConfig(_LocalRelayConfig config) async {
    final user = context.read<UserProvider>();
    final nameCtrl = TextEditingController(text: config.name);
    var syncToServer = config.syncToServer;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('修改本地连接配置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '配置名称'),
              ),
              const SizedBox(height: 8),
              SelectableText('唯一标识: ${config.id}'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: syncToServer,
                title: const Text('同步数据到服务器'),
                subtitle: Text(user.isLoggedIn
                    ? '开启后此配置接收的数据每3秒提交一次'
                    : '需要先登录才能开启或修改服务器同步'),
                onChanged: user.isLoggedIn
                    ? (value) => setDialogState(() => syncToServer = value)
                    : null,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack('请输入配置名称');
      return;
    }
    if (syncToServer) {
      try {
        await _api.upsertLocalRelay(hardwareId: config.id, name: name);
      } catch (e) {
        _snack('服务器同步配置失败: $e');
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除本地连接配置'),
        content: Text('确认删除 ${config.name}？本地配置会移除，服务器历史数据不会自动删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _configs.removeWhere((e) => e.id == config.id));
    await _saveConfigs();
  }

  Future<void> _openConnectPage(_LocalRelayConfig config) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocalRelayConnectPage(multi: widget.multi),
      ),
    );
    final managers = widget.multi.getManagerNotDisconnect();
    if (managers.isEmpty) return;
    final manager = managers.first;
    try {
      if (manager.status == CommStatus.connected &&
          manager.recvStatus != CommDataRecvStatus.recving) {
        await manager.startReceivingData();
      }
      setState(() {
        config.connectionId = manager.connectionId;
        config.connectionName = manager.getShowName();
      });
      await _saveConfigs();
    } catch (e) {
      _snack('连接成功，但开始接收数据失败: $e');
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
      });
      await _saveConfigs();
    } catch (e) {
      _snack('断开连接失败: $e');
    }
  }

  Future<void> _resumeConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    if (manager == null ||
        manager.status == CommStatus.disconnectedAfterConnected) {
      await _openConnectPage(config);
      return;
    }
    try {
      if (manager.status == CommStatus.disconnectByRemote) {
        await widget.multi.restartManager(manager);
      }
      if (manager.recvStatus == CommDataRecvStatus.waitStart) {
        await manager.startReceivingData();
      } else {
        await manager.resumeReceivingData();
      }
      setState(() {});
    } catch (e) {
      _snack('重新连接或开始接收失败: $e');
    }
  }

  ICommManager? _managerForConfig(_LocalRelayConfig config) {
    final connectionId = config.connectionId;
    if (connectionId == null || connectionId.isEmpty) return null;
    return widget.multi.getManagerByConnectionId(connectionId);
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
                onPressed: _createConfig,
                icon: const Icon(Icons.add_link),
                label: const Text('创建配置'),
              ),
              OutlinedButton.icon(
                onPressed: _loadConfigs,
                icon: const Icon(Icons.refresh),
                label: const Text('刷新'),
              ),
              Text(
                user.isLoggedIn ? '已登录，可同步到服务器' : '未登录，本地配置仅保存在当前设备',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _configs.isEmpty
                  ? ListView(children: const [
                      SizedBox(
                        height: 220,
                        child: Center(child: Text('暂无本地连接配置，请先创建配置')),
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
  late final SimpleDataProcessor _processor;
  Timer? _syncTimer;
  final List<_LocalRelayPacket> _history = [];
  final List<String> _pendingPayloadHex = [];
  final Set<String> _autoStartedConnectionIds = {};
  String? _selectedConnectionId;
  String? _syncError;
  bool _syncing = false;

  MonitorBoardApi get _api => MonitorBoardApi(GetIt.I<UserProvider>());

  @override
  void initState() {
    super.initState();
    _selectedConnectionId = widget.config.connectionId;
    _processor = context.read<SimpleDataProcessor>();
    _processor.addListener(_onProcessorChanged);
    _syncTimer =
        Timer.periodic(const Duration(seconds: 3), (_) => _flushSync());
  }

  @override
  void dispose() {
    _processor.removeListener(_onProcessorChanged);
    _syncTimer?.cancel();
    super.dispose();
  }

  void _onProcessorChanged() {
    for (final group in _processor.listDeviceGroupData) {
      if (_selectedConnectionId != null &&
          group.connectionId != _selectedConnectionId) {
        continue;
      }
      for (final data in group.data) {
        if (_history.any((e) => identical(e.data, data))) continue;
        final packet = _LocalRelayPacket(data);
        _history.insert(0, packet);
        _pendingPayloadHex.add(packet.payloadHex);
        widget.config.totalPackets += 1;
        widget.config.lastValue = _showValue(data);
        widget.config.lastDataTime = data.timestamp;
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _flushSync() async {
    final user = context.read<UserProvider>();
    if (!widget.config.syncToServer ||
        !user.isLoggedIn ||
        _pendingPayloadHex.isEmpty ||
        _syncing) {
      return;
    }
    final packets = List<String>.from(_pendingPayloadHex);
    setState(() {
      _syncing = true;
      _syncError = null;
    });
    try {
      await _api.uploadLocalRelayData(
        hardwareId: widget.config.id,
        name: widget.config.name,
        packets: packets,
      );
      _pendingPayloadHex.removeRange(0, packets.length);
    } catch (e) {
      _syncError = e.toString();
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _chooseDevice(ICommManager manager) async {
    if (mounted) {
      setState(() {
        _selectedConnectionId = manager.connectionId;
        widget.config.connectionId = manager.connectionId;
        widget.config.connectionName = manager.getShowName();
      });
    }
    await _startReceivingIfNeeded(manager);
  }

  Future<void> _disconnectDevice(ICommManager? manager) async {
    if (manager == null) return;
    try {
      await widget.multi.disconnectManager(manager);
      _autoStartedConnectionIds.remove(manager.connectionId);
      if (mounted) {
        setState(() {
          _selectedConnectionId = null;
          widget.config.connectionId = null;
          widget.config.connectionName = null;
          _syncError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _syncError = '断开连接失败: $e');
    }
  }

  Future<void> _pauseReceiving(ICommManager? manager) async {
    if (manager == null) return;
    await widget.multi.stopManager(manager);
    if (mounted) setState(() {});
  }

  Future<void> _resumeReceiving(ICommManager? manager) async {
    if (manager == null) return;
    try {
      if (manager.status == CommStatus.disconnectByRemote) {
        await widget.multi.restartManager(manager);
      }
      if (manager.recvStatus == CommDataRecvStatus.waitStart) {
        await manager.startReceivingData();
      } else {
        await manager.resumeReceivingData();
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _syncError = '重新连接或恢复接收失败: $e');
    }
  }

  Future<void> _startReceivingIfNeeded(ICommManager manager) async {
    if (_autoStartedConnectionIds.contains(manager.connectionId)) return;
    _autoStartedConnectionIds.add(manager.connectionId);
    if (manager.status != CommStatus.connected) return;
    if (manager.recvStatus == CommDataRecvStatus.recving) return;
    try {
      await manager.startReceivingData();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _syncError = '开始接收数据失败: $e');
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
    final user = context.watch<UserProvider>();
    final managers = widget.multi.getManagerNotDisconnect();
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
              recvStatus: selectedManager?.recvStatus,
              pendingCount: _pendingPayloadHex.length,
              syncing: _syncing,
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
            Text('历史曲线', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SizedBox(
              height: 220,
              child: CustomPaint(
                painter: _LocalMonitorChartPainter(_history),
                size: Size.infinite,
              ),
            ),
            const SizedBox(height: 16),
            Text('历史记录', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(connected ? '已连接，等待采集数据' : '未连接采集设备'),
                ),
              )
            else
              ..._history.map((item) => ListTile(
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
                      Text(manager?.getShowName() ?? '未连接采集设备',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text('连接状态: ${_commStatusText(manager?.status)}'),
                      Text('接收状态: ${_recvStatusText(manager?.recvStatus)}'),
                      if (manager != null)
                        Text('连接ID: ${manager!.connectionId}'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (connected &&
                    manager?.recvStatus == CommDataRecvStatus.recving)
                  OutlinedButton.icon(
                    onPressed: onPause,
                    icon: const Icon(Icons.pause),
                    label: const Text('暂停接收'),
                  ),
                if (connected &&
                    manager?.recvStatus != CommDataRecvStatus.recving)
                  OutlinedButton.icon(
                    onPressed: onResume,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('开始接收'),
                  ),
                if (disconnectedByRemote)
                  OutlinedButton.icon(
                    onPressed: onResume,
                    icon: const Icon(Icons.link),
                    label: const Text('重新连接'),
                  ),
                if (manager != null)
                  OutlinedButton.icon(
                    onPressed: onDisconnect,
                    icon: const Icon(Icons.link_off),
                    label: const Text('断开连接'),
                  ),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('连接采集设备'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('完成'),
          ),
        ],
      ),
      body: ScanBluetoothWidget(multi: multi),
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
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _LocalRelayConfigCard({
    required this.config,
    required this.manager,
    required this.onTap,
    required this.onConnect,
    required this.onDisconnect,
    required this.onResume,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final online = manager?.status == CommStatus.connected;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: online ? Colors.green : Colors.grey,
            child: Icon(online ? Icons.sensors : Icons.sensors_off,
                color: Colors.white),
          ),
          title: Text(config.name),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  '实时值: ${config.lastValue ?? '-'}  包数: ${config.totalPackets}'),
              Text(
                  '连接状态: ${_commStatusText(manager?.status)}  接收: ${_recvStatusText(manager?.recvStatus)}'),
              Text(
                  '采集设备: ${manager?.getShowName() ?? config.connectionName ?? '-'}'),
              Text('唯一标识: ${config.id}'),
              Text(
                  '同步服务器: ${config.syncToServer ? '是' : '否'}  最近: ${config.lastDataTime?.toIso8601String() ?? '-'}'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: onConnect,
                    icon: Icon(manager == null
                        ? Icons.bluetooth_searching
                        : Icons.refresh),
                    label: Text(manager == null ? '连接设备' : '重新连接'),
                  ),
                  if (manager != null &&
                      manager?.recvStatus != CommDataRecvStatus.recving)
                    OutlinedButton.icon(
                      onPressed: onResume,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('开始接收'),
                    ),
                  if (manager != null)
                    OutlinedButton.icon(
                      onPressed: onDisconnect,
                      icon: const Icon(Icons.link_off),
                      label: const Text('断开'),
                    ),
                ],
              ),
            ],
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'edit') onEdit();
              if (value == 'delete') onDelete();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('修改配置')),
              PopupMenuItem(value: 'delete', child: Text('删除配置')),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocalRelaySummaryCard extends StatelessWidget {
  final _LocalRelayConfig config;
  final String? selectedName;
  final bool connected;
  final CommDataRecvStatus? recvStatus;
  final int pendingCount;
  final bool syncing;
  final String? syncError;
  final bool canSync;

  const _LocalRelaySummaryCard({
    required this.config,
    required this.selectedName,
    required this.connected,
    required this.recvStatus,
    required this.pendingCount,
    required this.syncing,
    required this.syncError,
    required this.canSync,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('实时数据', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('当前值: ${config.lastValue ?? '-'}'),
            Text('在线状态: ${connected ? '在线' : '离线'}'),
            Text('累计包数: ${config.totalPackets}'),
            Text('最近数据时间: ${config.lastDataTime?.toIso8601String() ?? '-'}'),
            Text('本地配置ID: ${config.id}'),
            Text('当前采集设备: ${selectedName ?? '未选择'}'),
            Text('接收状态: ${_recvStatusText(recvStatus)}'),
            Text('服务器同步: ${config.syncToServer ? '开启' : '关闭'}'),
            if (config.syncToServer)
              Text('待同步包数: $pendingCount${syncing ? '  同步中...' : ''}'),
            if (config.syncToServer && !canSync)
              const Text('未登录，暂不提交服务器', style: TextStyle(color: Colors.orange)),
            if (syncError != null)
              Text(syncError!, style: const TextStyle(color: Colors.red)),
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
  });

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
      };
}

class _LocalRelayPacket {
  final ParsedData data;

  _LocalRelayPacket(this.data);

  String get payloadHex {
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

String _recvStatusText(CommDataRecvStatus? status) {
  switch (status) {
    case CommDataRecvStatus.recving:
      return '接收中';
    case CommDataRecvStatus.stopped:
      return '已暂停';
    case CommDataRecvStatus.waitStart:
      return '等待开始';
    case null:
      return '未连接';
  }
}

String _commStatusText(CommStatus? status) {
  switch (status) {
    case CommStatus.connected:
      return '已连接';
    case CommStatus.disconnectByRemote:
      return '蓝牙已断开';
    case CommStatus.disconnectedAfterConnected:
      return '已断开';
    case null:
      return '未连接';
  }
}

int _pow10(int n) {
  var result = 1;
  for (var i = 0; i < n; i++) {
    result *= 10;
  }
  return result;
}
