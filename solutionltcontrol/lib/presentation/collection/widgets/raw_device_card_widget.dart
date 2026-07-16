import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/presentation/collection/pages/raw_data_fullscreen_page.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/collection_shared_widgets.dart';
import 'package:solutionltcontrol/presentation/common/widgets/text_editing_controller_host.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/monitor_board_data_card.dart';
import 'package:solutionltcontrol/presentation/report/widgets/raw_data_record_detail_page.dart';
import 'package:solutionltcontrol/presentation/report/widgets/raw_data_report_widget.dart';
import '../raw_data_monitor_view_model.dart';

class RawDeviceCardWidget extends StatelessWidget {
  final LiteCollectionDeviceEntry entry;
  final RawDataMonitorViewModel viewModel;
  final VoidCallback onConnectDevice;

  const RawDeviceCardWidget({
    super.key,
    required this.entry,
    required this.viewModel,
    required this.onConnectDevice,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final device = entry.manager;
    final connected = device?.status == CommStatus.connected;
    final receiving = device?.recvStatus == CommDataRecvStatus.recving;
    final hasActiveMeasurement =
        device?.activeRawDataCollectionRecordId != null;
    final rawData = viewModel.getRawData(entry.deviceId);
    final deviceName = device?.getShowName() ?? entry.name;
    final parsedDeviceName = viewModel.getParsedDeviceName(entry);

    return MonitorBoardDataCard(
      id: 'lite_${entry.deviceId}',
      title: deviceName,
      subtitle: parsedDeviceName.isEmpty ? null : parsedDeviceName,
      online: connected && receiving,
      data: const [],
      showChart: false,
      onTap: () => _openReports(context),
      trailing: PopupMenuButton<String>(
        tooltip: context
            .read<DownloadLanguageProvider>()
            .translate('mb.local.config_operations'),
        onSelected: (value) {
          if (value == 'report') _openReports(context);
          if (value == 'edit') _editConfig(context);
          if (value == 'delete') _deleteConfig(context);
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'report',
            child: Text(
              context
                  .read<DownloadLanguageProvider>()
                  .translate('mb_server.measurement_reports'),
            ),
          ),
          PopupMenuItem(
            value: 'edit',
            child: Text(context
                .read<DownloadLanguageProvider>()
                .translate('mb.local.edit_config_menu')),
          ),
          PopupMenuItem(
            value: 'delete',
            child: Text(context
                .read<DownloadLanguageProvider>()
                .translate('mb.local.delete_config_menu')),
          ),
        ],
      ),
      actions: CollectionDeviceActions(
        manager: device,
        connected: connected,
        receiving: receiving,
        hasActiveMeasurement: hasActiveMeasurement,
        resumeLabel: device?.recvStatus == CommDataRecvStatus.stopped &&
            hasActiveMeasurement,
        onConnect: onConnectDevice,
        onDisconnect: () => _disconnect(context, hasActiveMeasurement),
        onStartOrResume: () => _startOrResume(context),
        onStop: () => viewModel.pauseReceiving(entry),
        onFinish: () => _finishReceiving(context),
        // 设备端主动断开且本次检测尚未结束时，保留红色断开图标。
        // 检测保存/放弃后 manager 会被移除，页面自然恢复为初始未连接状态。
        showDisconnectedStatusIcon: hasActiveMeasurement &&
            device?.status == CommStatus.disconnectByRemote,
      ),
      content: _RawDataEditor(
        rawData: rawData,
        onFullscreen: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => RawDataFullscreenPage(
                viewModel: viewModel,
                deviceId: entry.deviceId,
                deviceName: deviceName,
              ),
            ),
          );
        },
      ),
      footer: _formatBluetoothFooter(
        lang: lang,
        name: device?.getDeviceName() ?? deviceName,
        id: device?.getDeviceId() ?? entry.deviceId,
        manager: device,
      ),
    );
  }

  Future<void> _disconnect(
    BuildContext context,
    bool hasActiveMeasurement,
  ) async {
    if (hasActiveMeasurement) {
      final lang = context.read<DownloadLanguageProvider>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lang.translate('lite_collection.finish_before_disconnect'),
          ),
        ),
      );
      return;
    }
    await viewModel.disconnectDevice(entry);
  }

  Future<void> _startOrResume(BuildContext context) async {
    if (!entry.config.nameConfigured) {
      final nameSet = await _promptSetDeviceName(context);
      if (!nameSet) return;
    }
    await viewModel.startOrResumeReceiving(entry);
  }

  Future<bool> _promptSetDeviceName(BuildContext context) async {
    final lang = context.read<DownloadLanguageProvider>();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        initialText: entry.name,
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('mb.local.set_device_name')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: lang.translate('mb.local.device_name'),
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  _formatConnectionIdentity(
                    entry.manager,
                    entry.deviceId,
                    lang,
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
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
              onPressed: () => Navigator.pop(context, controller.text),
              child: Text(lang.translate('common.confirm')),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return false;
    if (name == null) return false;
    if (name.trim().isEmpty) {
      _snack(context, lang.translate('mb.local.enter_device_name'));
      return false;
    }
    await viewModel.renameDevice(entry, name);
    return true;
  }

  Future<void> _finishReceiving(BuildContext context) async {
    final lang = context.read<DownloadLanguageProvider>();
    final result = await showDialog<_FinishReceivingDialogResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => TextEditingControllerHost(
        initialText: '${entry.name}-${_formatDateTime(DateTime.now())}',
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('measurement.save_report')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: lang.translate('measurement.report_name'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                const _FinishReceivingDialogResult.discard(),
              ),
              child: Text(lang.translate('measurement.discard')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                const _FinishReceivingDialogResult.cancel(),
              ),
              child: Text(lang.translate('measurement.handle_later')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                _FinishReceivingDialogResult.save(controller.text),
              ),
              child: Text(lang.translate('common.save')),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;

    if (result?.action == _FinishReceivingDialogAction.discard) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('measurement.confirm_discard_title')),
          content: Text(lang.translate('measurement.confirm_discard_message')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('measurement.confirm_discard')),
            ),
          ],
        ),
      );
      if (!context.mounted) return;
      if (confirm == true) {
        await viewModel.discardReceiving(entry);
      }
      return;
    }
    if (result?.action != _FinishReceivingDialogAction.save) return;
    final reportName = result!.reportName.trim();
    if (reportName.isEmpty) {
      _snack(context, lang.translate('mb_server.enter_report_name'));
      await _finishReceiving(context);
      return;
    }
    await viewModel.finishReceiving(entry, reportName);
    if (!context.mounted) return;
    _snack(context, lang.translate('mb_server.report_saved'));
  }

  Future<void> _openReports(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(entry.name)),
          body: RawDataReportWidget(
            uidPrefix: viewModel.recordPrefixForDevice(entry.deviceId),
          ),
        ),
      ),
    );
  }

  Future<void> _editConfig(BuildContext context) async {
    final lang = context.read<DownloadLanguageProvider>();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        initialText: entry.name,
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('mb.local.edit_config')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: lang.translate('mb.local.device_name'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: Text(lang.translate('common.confirm')),
            ),
          ],
        ),
      ),
    );
    if (name == null) return;
    await viewModel.renameDevice(entry, name);
  }

  Future<void> _deleteConfig(BuildContext context) async {
    final lang = context.read<DownloadLanguageProvider>();
    final manager = entry.manager;
    // disconnectByRemote 表示物理连接已经断开，不能再按“仍在连接”拦截。
    // 只有连接确实存在，或测量尚未结束时，才禁止删除配置。
    if (manager?.activeRawDataCollectionRecordId?.isNotEmpty == true) {
      _snack(
        context,
        lang.translate('lite_collection.finish_before_disconnect'),
      );
      return;
    }
    if (manager?.status == CommStatus.connected) {
      _snack(context, lang.translate('mb.local.disconnect_before_delete'));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('mb.local.delete_config_title')),
        content: Text(lang
            .translate('mb.local.delete_config_content')
            .replaceAll('{name}', entry.name)),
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
    if (confirmed == true) {
      await viewModel.deleteDeviceConfig(entry);
    }
  }
}

enum _FinishReceivingDialogAction { save, discard, cancel }

class _FinishReceivingDialogResult {
  final _FinishReceivingDialogAction action;
  final String reportName;

  const _FinishReceivingDialogResult.save(this.reportName)
      : action = _FinishReceivingDialogAction.save;

  const _FinishReceivingDialogResult.discard()
      : action = _FinishReceivingDialogAction.discard,
        reportName = '';

  const _FinishReceivingDialogResult.cancel()
      : action = _FinishReceivingDialogAction.cancel,
        reportName = '';
}

String _formatBluetoothFooter({
  required DownloadLanguageProvider lang,
  required String? name,
  required String id,
  required ICommManager? manager,
}) {
  final displayName = (name ?? '').trim();
  final identity = id.trim();
  final isSerial = manager?.getDeviceType() == DeviceType.serial ||
      _looksLikeWindowsSerialPortName(displayName) ||
      _isWindowsSerialDeviceId(identity);
  if (isSerial) {
    final parts = <String>[
      if (displayName.isNotEmpty)
        lang.translate('connection.serial_name', {'name': displayName}),
      if (identity.isNotEmpty && identity != displayName)
        lang.translate('connection.device_id', {'id': identity}),
    ];
    return parts.join('\n');
  }
  final parts = <String>[
    if (displayName.isNotEmpty)
      lang.translate('connection.bluetooth_name', {'name': displayName}),
    if (identity.isNotEmpty)
      lang.translate('connection.mac', {'mac': identity}),
  ];
  return parts.join('\n');
}

String _formatConnectionIdentity(
  ICommManager? manager,
  String fallbackId,
  DownloadLanguageProvider lang,
) {
  final id = manager?.getDeviceId().trim() ?? fallbackId.trim();
  if (manager?.getDeviceType() == DeviceType.serial) {
    final portName = manager?.getDeviceName()?.trim() ?? '';
    if (portName.isNotEmpty) {
      return lang.translate('connection.serial_name', {'name': portName});
    }
    return lang.translate('connection.device_id', {'id': id});
  }
  return lang.translate('connection.mac', {'mac': id});
}

bool _looksLikeWindowsSerialPortName(String? value) {
  final text = (value ?? '').trim();
  return RegExp(r'^(COM\d+|\\\\\.\\COM\d+)(\s*\(.*\))?$', caseSensitive: false)
      .hasMatch(text);
}

bool _isWindowsSerialDeviceId(String? value) {
  return (value ?? '').trim().toLowerCase().startsWith('win-serial-');
}

String _formatDateTime(DateTime value) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)} '
      '${two(value.hour)}:${two(value.minute)}:${two(value.second)}';
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class LiteRawDataReportsPage extends StatefulWidget {
  final LiteCollectionDeviceEntry entry;
  final RawDataMonitorViewModel viewModel;

  const LiteRawDataReportsPage({
    super.key,
    required this.entry,
    required this.viewModel,
  });

  @override
  State<LiteRawDataReportsPage> createState() => _LiteRawDataReportsPageState();
}

class _LiteRawDataReportsPageState extends State<LiteRawDataReportsPage> {
  late Future<List<RawDataCollectionRecordEntity>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.viewModel.loadDeviceRecords(widget.entry);
  }

  void _reload() {
    setState(() {
      _future = widget.viewModel.loadDeviceRecords(widget.entry);
    });
  }

  Future<void> _openRecord(RawDataCollectionRecordEntity record) async {
    await widget.viewModel.loadRecordPackets(record);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RawDataRecordDetailPage(
          record: record,
          onDelete: () async {
            await widget.viewModel.deleteRecord(record.uid);
            if (!mounted) return;
            Navigator.of(context).pop();
          },
          onExport: () {},
          onShare: () {},
        ),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry.name),
        actions: [
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: FutureBuilder<List<RawDataCollectionRecordEntity>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final records = snapshot.data ?? const [];
          if (records.isEmpty) {
            return Center(
              child: Text(lang.translate('mb_server.no_measurement_reports')),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: records.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final record = records[index];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(record.showName ?? record.uid),
                  subtitle: Text(
                    record.createDateTime?.toString().substring(0, 19) ?? '',
                  ),
                  onTap: () => _openRecord(record),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'open') _openRecord(record);
                      if (value == 'delete') {
                        widget.viewModel.deleteRecord(record.uid).then((_) {
                          if (mounted) _reload();
                        });
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'open',
                        child: Text(lang.translate('common.view_detail')),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(lang.translate('report.delete'),
                            style: const TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _RawDataEditor extends StatefulWidget {
  final String rawData;
  final VoidCallback onFullscreen;

  const _RawDataEditor({
    required this.rawData,
    required this.onFullscreen,
  });

  @override
  State<_RawDataEditor> createState() => _RawDataEditorState();
}

class _RawDataEditorState extends State<_RawDataEditor> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.rawData);
  }

  @override
  void didUpdateWidget(covariant _RawDataEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rawData == widget.rawData) return;
    _controller.text = widget.rawData;
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: SizedBox(
        height: 180,
        child: GestureDetector(
          onDoubleTap: widget.onFullscreen,
          child: TextField(
            controller: _controller,
            readOnly: true,
            expands: true,
            minLines: null,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            decoration: InputDecoration(
              filled: true,
              fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
              contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: scheme.outline.withValues(alpha: 0.2),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: scheme.outline.withValues(alpha: 0.2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
