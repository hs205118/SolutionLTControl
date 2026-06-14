import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:url_launcher/url_launcher.dart';

class ServerNativeMonitorTab extends StatefulWidget {
  const ServerNativeMonitorTab({super.key});

  @override
  State<ServerNativeMonitorTab> createState() => _ServerNativeMonitorTabState();
}

class _ServerNativeMonitorTabState extends State<ServerNativeMonitorTab> {
  Timer? _timer;
  bool _loading = false;
  bool _firstLoad = true;
  int _refreshCountdown = 3;
  String? _error;
  Map<String, dynamic>? _snapshot;

  MonitorBoardApi get _api => MonitorBoardApi(GetIt.I<UserProvider>());

  List<Map<String, dynamic>> get _devices {
    final list = _snapshot?['Devices'] as List? ?? const [];
    return list.cast<Map<String, dynamic>>();
  }

  @override
  void initState() {
    super.initState();
    _reload();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = _refreshCountdown - 1;
      setState(() => _refreshCountdown = next <= 0 ? 3 : next);
      if (next <= 0) _reload(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _reload({bool silent = false}) async {
    if (_loading && silent) return;
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final data = await _api.snapshot();
      if (!mounted) return;
      setState(() {
        _snapshot = (data['Data'] as Map).cast<String, dynamic>();
        _error = null;
        _firstLoad = false;
        _refreshCountdown = 3;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _firstLoad = false;
      });
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _bindRelay() async {
    final nameCtrl = TextEditingController();
    final hardwareCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('绑定中转设备'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '设备名称')),
            TextField(
                controller: hardwareCtrl,
                decoration: const InputDecoration(labelText: '硬件ID')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('绑定')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final msg = await _api.bindRelay(
          hardwareId: hardwareCtrl.text.trim(), name: nameCtrl.text.trim());
      _snack(msg);
      await _reload();
    } catch (e) {
      _snack('绑定失败: $e');
    }
  }

  Future<void> _share() async {
    final shareable = _devices.where((d) => d['IsOwner'] == true).toList();
    final selected = <int>{};
    final loginCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('共享设备'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: loginCtrl,
                    decoration: const InputDecoration(labelText: '接收账号')),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: shareable.map((device) {
                      final id = device['DeviceId'] as int;
                      return CheckboxListTile(
                        dense: true,
                        value: selected.contains(id),
                        onChanged: (value) => setDialogState(() {
                          if (value == true) {
                            selected.add(id);
                          } else {
                            selected.remove(id);
                          }
                        }),
                        title: Text(device['Name']?.toString() ?? '-'),
                        subtitle:
                            Text(device['BusinessDeviceId']?.toString() ?? ''),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('发送邀请')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final msg = await _api.share(selected.toList(), loginCtrl.text.trim());
      _snack(msg);
    } catch (e) {
      _snack('共享失败: $e');
    }
  }

  Future<void> _showInvitations() async {
    try {
      final list = await _api.invitations();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (context, index) {
            final item = list[index];
            final pending = item['Status'] == 'pending';
            return ListTile(
              title: Text(item['DeviceName']?.toString() ?? '-'),
              subtitle: Text(
                  '来自: ${item['FromLoginName'] ?? '-'}\n状态: ${item['Status']}  时间: ${item['Time'] ?? ''}'),
              isThreeLine: true,
              trailing: pending
                  ? Wrap(
                      children: [
                        TextButton(
                          onPressed: () async {
                            Navigator.pop(context);
                            _snack(await _api.invitationAction(
                                item['InviteId'] as int, 'accept'));
                            await _reload();
                          },
                          child: const Text('接受'),
                        ),
                        TextButton(
                          onPressed: () async {
                            Navigator.pop(context);
                            _snack(await _api.invitationAction(
                                item['InviteId'] as int, 'reject'));
                          },
                          child: const Text('拒绝'),
                        ),
                      ],
                    )
                  : null,
            );
          },
        ),
      );
    } catch (e) {
      _snack('加载共享邀请失败: $e');
    }
  }

  Future<void> _activate(Map<String, dynamic> device) async {
    final activation =
        (device['Activation'] as Map?)?.cast<String, dynamic>() ?? const {};
    final needsCode = activation['ActivationCodeEnabled'] == true;
    final codeCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('激活 ${device['Name'] ?? ''}'),
        content: needsCode
            ? TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(labelText: '激活码'))
            : const Text('当前服务器允许免费激活，将为设备延长服务期。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('激活')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final msg = await _api.activate(device['BusinessDeviceId'].toString(),
          cardCode: codeCtrl.text.trim());
      _snack(msg);
      await _reload();
    } catch (e) {
      _snack('激活失败: $e');
    }
  }

  Future<void> _unbind(Map<String, dynamic> device) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认解绑'),
        content: const Text('解绑会清空该设备服务器历史数据，请确认。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('解绑')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final msg = await _api.unbind(device['BindingId'] as int);
      _snack(msg);
      await _reload();
    } catch (e) {
      _snack('解绑失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    if (!user.isLoggedIn || (user.token ?? '').isEmpty) {
      return const Center(child: Text('请先在个人中心登录后查看服务端设备'));
    }
    return Column(
      children: [
        _buildToolbar(),
        if (_loading || _firstLoad) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: _devices.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 220, child: Center(child: Text('暂无绑定设备')))
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _devices.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _DeviceCard(
                      device: _devices[index],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => DeviceDetailPage(
                                device: _devices[index], api: _api)),
                      ),
                      onActivate: () => _activate(_devices[index]),
                      onUnbind: () => _unbind(_devices[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar() {
    final serverTime = _snapshot?['ServerTime']?.toString();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
              onPressed: _bindRelay,
              icon: const Icon(Icons.add_link),
              label: const Text('绑定设备')),
          OutlinedButton.icon(
              onPressed: _share,
              icon: const Icon(Icons.share),
              label: const Text('共享设备')),
          OutlinedButton.icon(
              onPressed: _showInvitations,
              icon: const Icon(Icons.mail_outline),
              label: const Text('共享邀请')),
          OutlinedButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
              label: const Text('刷新')),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: Theme.of(context).colorScheme.primary, width: 1.5),
                ),
                child: Text(
                  '$_refreshCountdown',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        height: 1,
                      ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                  '$_refreshCountdown秒后自动刷新${serverTime == null ? '' : '  $serverTime'}',
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final Map<String, dynamic> device;
  final VoidCallback onTap;
  final VoidCallback onActivate;
  final VoidCallback onUnbind;

  const _DeviceCard(
      {required this.device,
      required this.onTap,
      required this.onActivate,
      required this.onUnbind});

  @override
  Widget build(BuildContext context) {
    final active = ((device['Activation'] as Map?)?['IsActive'] == true);
    final online = device['IsOnline'] == true;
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
                    backgroundColor: online ? Colors.green : Colors.grey,
                    child: Icon(
                      online ? Icons.sensors : Icons.sensors_off,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      device['Name']?.toString() ?? '-',
                      softWrap: true,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<String>(
                    tooltip: '设备操作',
                    onSelected: (value) {
                      if (value == 'activate') onActivate();
                      if (value == 'unbind') onUnbind();
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                          value: 'activate',
                          child: Text(active ? '续期/激活' : '激活')),
                      const PopupMenuItem(value: 'unbind', child: Text('解绑')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _MetricGrid(
                items: [
                  _MetricItem('实时值', '${device['ShowValue'] ?? '-'}',
                      emphasized: true),
                  _MetricItem('包数', '${device['TotalPackets'] ?? 0}',
                      emphasized: true),
                  _MetricItem('在线状态', online ? '在线' : '离线'),
                  _MetricItem('最近', _formatDateTimeText(device['LastDataTime']),
                      compact: true),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'ID: ${device['HardwareId'] ?? '-'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DeviceDetailPage extends StatefulWidget {
  final Map<String, dynamic> device;
  final MonitorBoardApi api;

  const DeviceDetailPage({super.key, required this.device, required this.api});

  @override
  State<DeviceDetailPage> createState() => _DeviceDetailPageState();
}

class _DeviceDetailPageState extends State<DeviceDetailPage> {
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _rows = const [];
  List<Map<String, dynamic>> _chart = const [];

  int get _deviceId => widget.device['DeviceId'] as int;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _loading = true);
    try {
      final data = await widget.api.history(_deviceId, perPage: 200);
      if (!mounted) return;
      setState(() {
        _rows =
            ((data['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _chart = ((data['ChartPoints'] as List?) ?? const [])
            .cast<Map<String, dynamic>>();
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export() async {
    final uri = widget.api.exportUri(_deviceId);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法打开导出链接')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.device['Name']?.toString() ?? '设备详情'),
        actions: [
          IconButton(onPressed: _loadHistory, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: _export, icon: const Icon(Icons.download)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadHistory,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildSummary(),
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            Text('历史曲线', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SizedBox(
                height: 220,
                child: CustomPaint(
                    painter: _MonitorChartPainter(_chart),
                    size: Size.infinite)),
            const SizedBox(height: 16),
            Text('历史记录', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ..._rows.map((row) => ListTile(
                  dense: true,
                  title: Text(row['ShowValue']?.toString() ?? '-'),
                  subtitle: Text(
                      '${row['Time'] ?? ''}  设备码:${row['DeviceCode'] ?? '-'}  单位:${row['UnitCode'] ?? '-'}'),
                )),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('实时数据', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _MetricGrid(
              items: [
                _MetricItem('当前值', '${widget.device['ShowValue'] ?? '-'}',
                    emphasized: true),
                _MetricItem('累计包数', '${widget.device['TotalPackets'] ?? 0}',
                    emphasized: true),
                _MetricItem(
                    '在线状态', widget.device['IsOnline'] == true ? '在线' : '离线'),
                _MetricItem('最近数据时间',
                    _formatDateTimeText(widget.device['LastDataTime']),
                    compact: true),
                _MetricItem(
                    '业务设备ID', '${widget.device['BusinessDeviceId'] ?? '-'}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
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

String _formatDateTimeText(dynamic value) {
  final text = value?.toString() ?? '';
  if (text.isEmpty) return '-';
  final parsed = DateTime.tryParse(text);
  if (parsed == null) {
    return text.length > 19 ? text.substring(0, 19) : text;
  }
  final local = parsed.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}:${twoDigits(local.second)}';
}

class _MonitorChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> points;

  _MonitorChartPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFFF8FAFC);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
        bg);
    final grid = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (points.length < 2) return;
    final values =
        points.map((p) => double.tryParse('${p['Value']}') ?? 0).toList();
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
  bool shouldRepaint(covariant _MonitorChartPainter oldDelegate) =>
      oldDelegate.points != points;
}
