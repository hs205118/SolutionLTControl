import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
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
    final lang = context.read<DownloadLanguageProvider>();
    final nameCtrl = TextEditingController();
    final hardwareCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('mb_server.bind_device')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                    labelText: lang.translate('mb_server.device_name'))),
            TextField(
                controller: hardwareCtrl,
                decoration: InputDecoration(
                    labelText: lang.translate('mb_server.hardware_id'))),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('mb_server.bind'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.bindRelay(
          hardwareId: hardwareCtrl.text.trim(), name: nameCtrl.text.trim());
      _snack(lang.translate('mb_server.bind_success_activate_hint'));
      await _reload();
    } catch (e) {
      _snack(lang
          .translate('mb_server.bind_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _share() async {
    final lang = context.read<DownloadLanguageProvider>();
    final shareable = _devices.where((d) => d['IsOwner'] == true).toList();
    final selected = <int>{};
    final loginCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(lang.translate('mb_server.share_device')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: loginCtrl,
                    decoration: InputDecoration(
                        labelText:
                            lang.translate('mb_server.recipient_account'))),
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
                child: Text(lang.translate('common.cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(lang.translate('mb_server.send_invitation'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final msg = await _api.share(selected.toList(), loginCtrl.text.trim());
      _snack(msg);
    } catch (e) {
      _snack(lang
          .translate('mb_server.share_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _showInvitations() async {
    final lang = context.read<DownloadLanguageProvider>();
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
                          child: Text(lang.translate('mb_server.accept')),
                        ),
                        TextButton(
                          onPressed: () async {
                            Navigator.pop(context);
                            _snack(await _api.invitationAction(
                                item['InviteId'] as int, 'reject'));
                          },
                          child: Text(lang.translate('mb_server.reject')),
                        ),
                      ],
                    )
                  : null,
            );
          },
        ),
      );
    } catch (e) {
      _snack(lang
          .translate('mb_server.load_invitation_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _activate(Map<String, dynamic> device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final activation =
        (device['Activation'] as Map?)?.cast<String, dynamic>() ?? const {};
    final needsCode = activation['ActivationCodeEnabled'] == true;
    final codeCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
            '${lang.translate('mb_server.activate')} ${device['Name'] ?? ''}'),
        content: needsCode
            ? TextField(
                controller: codeCtrl,
                decoration: InputDecoration(
                    labelText: lang.translate('mb_server.activation_code')))
            : Text(lang.translate('mb_server.free_activation_hint')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('mb_server.activate'))),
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
      _snack(lang
          .translate('mb_server.activation_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _unbind(Map<String, dynamic> device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('mb_server.confirm_unbind_title')),
        content: Text(lang.translate('mb_server.confirm_unbind_content')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('mb_server.unbind'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final msg = await _api.unbind(device['BindingId'] as int);
      _snack(msg);
      await _reload();
    } catch (e) {
      _snack(lang
          .translate('mb_server.unbind_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final lang = context.read<DownloadLanguageProvider>();
    if (!user.isLoggedIn || (user.token ?? '').isEmpty) {
      return Center(
          child: Text(lang.translate('mb_server.please_login_first')));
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
                ? ListView(children: [
                    SizedBox(
                        height: 220,
                        child: Center(
                            child: Text(
                                lang.translate('mb_server.no_bound_devices'))))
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
    final lang = context.read<DownloadLanguageProvider>();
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
              label: Text(lang.translate('mb_server.bind_device_btn'))),
          OutlinedButton.icon(
              onPressed: _share,
              icon: const Icon(Icons.share),
              label: Text(lang.translate('mb_server.share_device_btn'))),
          OutlinedButton.icon(
              onPressed: _showInvitations,
              icon: const Icon(Icons.mail_outline),
              label: Text(lang.translate('mb_server.share_invitation_btn'))),
          OutlinedButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
              label: Text(lang.translate('refresh'))),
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
                  lang
                          .translate('mb_server.auto_refresh_countdown')
                          .replaceAll('{count}', '$_refreshCountdown') +
                      (serverTime == null ? '' : '  $serverTime'),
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
    final lang = context.read<DownloadLanguageProvider>();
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
                    tooltip: lang.translate('mb_server.device_operations'),
                    onSelected: (value) {
                      if (value == 'activate') onActivate();
                      if (value == 'unbind') onUnbind();
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                          value: 'activate',
                          child: Text(active
                              ? lang.translate('mb_server.renew_activate')
                              : lang.translate('mb_server.activate'))),
                      PopupMenuItem(
                          value: 'unbind',
                          child: Text(lang.translate('mb_server.unbind'))),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _MetricGrid(
                items: [
                  _MetricItem(lang.translate('mb_server.realtime_value'),
                      '${device['ShowValue'] ?? '-'}',
                      emphasized: true),
                  _MetricItem(lang.translate('mb_server.packets'),
                      '${device['TotalPackets'] ?? 0}',
                      emphasized: true),
                  _MetricItem(
                      lang.translate('mb_server.online_status'),
                      online
                          ? lang.translate('mb_server.online')
                          : lang.translate('mb_server.offline')),
                  _MetricItem(lang.translate('mb_server.recent'),
                      _formatDateTimeText(device['LastDataTime']),
                      compact: true),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                lang.translate('mb_server.business_device_id').replaceAll(
                    '{id}', device['HardwareId']?.toString() ?? '-'),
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
  Timer? _summaryTimer;
  bool _loading = false;
  String? _error;
  late Map<String, dynamic> _device;
  List<Map<String, dynamic>> _rows = const [];
  List<Map<String, dynamic>> _chart = const [];
  List<Map<String, dynamic>> _activationRecords = const [];

  int get _deviceId => widget.device['DeviceId'] as int;

  @override
  void initState() {
    super.initState();
    _device = Map<String, dynamic>.from(widget.device);
    _loadHistory();
    _summaryTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) _refreshDeviceSummary();
    });
  }

  @override
  void dispose() {
    _summaryTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshDeviceSummary() async {
    try {
      final data = await widget.api.snapshot();
      final snapshot = (data['Data'] as Map).cast<String, dynamic>();
      final devices = ((snapshot['Devices'] as List?) ?? const [])
          .cast<Map<String, dynamic>>();
      final current = devices.cast<Map<String, dynamic>?>().firstWhere(
            (device) => device?['DeviceId'] == _deviceId,
            orElse: () => null,
          );
      if (current == null || !mounted) return;
      setState(() {
        _device = Map<String, dynamic>.from(current);
      });
    } catch (_) {
      // The API layer writes detailed diagnostics; keep the detail page stable.
    }
  }

  Future<void> _loadHistory() async {
    setState(() => _loading = true);
    try {
      await _refreshDeviceSummary();
      final data = await widget.api.history(_deviceId, perPage: 200);
      final records = await widget.api.activationRecords(_deviceId);
      if (!mounted) return;
      setState(() {
        _rows =
            ((data['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _chart = ((data['ChartPoints'] as List?) ?? const [])
            .cast<Map<String, dynamic>>();
        _activationRecords = ((records['Data'] as List?) ?? const [])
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
    final lang = context.read<DownloadLanguageProvider>();
    final uri = widget.api.exportUri(_deviceId);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(lang.translate('mb_server.cannot_open_export_link'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_device['Name']?.toString() ??
            lang.translate('mb_server.device_detail')),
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
            Text(lang.translate('mb_server.history_chart'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SizedBox(
                height: 220,
                child: CustomPaint(
                    painter: _MonitorChartPainter(_chart),
                    size: Size.infinite)),
            const SizedBox(height: 16),
            Text(lang.translate('mb_server.history_records'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ..._rows.map((row) => ListTile(
                  dense: true,
                  title: Text(row['ShowValue']?.toString() ?? '-'),
                  subtitle: Text(
                      '${row['Time'] ?? ''}  设备码:${row['DeviceCode'] ?? '-'}  单位:${row['UnitCode'] ?? '-'}'),
                )),
            const SizedBox(height: 16),
            Text(lang.translate('mb_server.activation_records'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_activationRecords.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  lang.translate('mb_server.no_activation_records'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              ..._activationRecords.map((record) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.key_outlined),
                    title: Text(
                      '${record['ActivationTypeLabel'] ?? '-'} · ${record['DurationDays'] ?? 0} ${lang.translate('mb_server.days')}',
                    ),
                    subtitle: Text(
                      '${lang.translate('mb_server.activation_time')}: ${record['ActionTime'] ?? '-'}\n'
                      '${lang.translate('mb_server.expire_before')}: ${record['StartDate'] ?? '-'}  '
                      '${lang.translate('mb_server.expire_after')}: ${record['EndDate'] ?? '-'}\n'
                      '${lang.translate('mb_server.card_type')}: ${record['CardType'] ?? '-'}  '
                      '${lang.translate('mb_server.operator')}: ${record['Operator'] ?? '-'}',
                    ),
                    isThreeLine: true,
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    final lang = context.read<DownloadLanguageProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(lang.translate('mb_server.realtime_data'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _MetricGrid(
              items: [
                _MetricItem(lang.translate('mb_server.current_value'),
                    '${_device['ShowValue'] ?? '-'}',
                    emphasized: true),
                _MetricItem(lang.translate('mb_server.total_packets'),
                    '${_device['TotalPackets'] ?? 0}',
                    emphasized: true),
                _MetricItem(
                    lang.translate('mb_server.online_status'),
                    _device['IsOnline'] == true
                        ? lang.translate('mb_server.online')
                        : lang.translate('mb_server.offline')),
                _MetricItem(lang.translate('mb_server.last_data_time'),
                    _formatDateTimeText(_device['LastDataTime']),
                    compact: true),
                _MetricItem(lang.translate('mb_server.business_device_id'),
                    '${_device['BusinessDeviceId'] ?? '-'}'),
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
