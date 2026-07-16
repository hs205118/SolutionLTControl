import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/platform_utils.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/adaptive_device_grid.dart';
import 'package:solutionltcontrol/presentation/common/widgets/text_editing_controller_host.dart';
import 'package:solutionltcontrol/presentation/report/widgets/monitor_board_report_widget.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/report/measurement_report_cache_service.dart';
import 'package:solutionltcontrol/services/report/measurement_live_sync_service.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';

import 'monitor_board_data_card.dart';

Future<void> _saveMonitorBoardExportCsv({
  required BuildContext context,
  required MonitorBoardApi api,
  required int deviceId,
  int? sessionId,
  required String suggestedName,
}) async {
  final lang = context.read<DownloadLanguageProvider>();
  final fileName = _csvFileName(suggestedName);
  try {
    final Uint8List bytes = await api.exportBytes(
      deviceId,
      sessionId: sessionId,
    );
    String? outputFile = await FilePicker.platform.saveFile(
      dialogTitle: lang.translate('common.save'),
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: ['csv'],
      bytes: bytes,
    );
    if (outputFile == null) return;
    if (!Platform.isAndroid && !Platform.isIOS) {
      if (!outputFile.toLowerCase().endsWith('.csv')) {
        outputFile = '$outputFile.csv';
      }
      await File(outputFile).writeAsBytes(bytes);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(lang.translate('report.export_success'))),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${lang.translate('report.export_failed_prefix')}: $e'),
      ),
    );
  }
}

String _csvFileName(String suggestedName) {
  final normalized =
      suggestedName.trim().isEmpty ? 'monitor_report' : suggestedName;
  final safeName = normalized.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final baseName = safeName.toLowerCase().endsWith('.csv')
      ? safeName.substring(0, safeName.length - 4)
      : safeName;
  return '${baseName}_${DateTime.now().millisecondsSinceEpoch}.csv';
}

Future<String> _loadMeasurementClientInstanceId() async {
  const key = 'measurement_client_instance_id_v1';
  final preferences = await SharedPreferences.getInstance();
  final existing = preferences.getString(key);
  if (existing?.isNotEmpty == true) return existing!;
  final generated = const Uuid().v4();
  await preferences.setString(key, generated);
  return generated;
}

class ServerNativeMonitorTab extends StatefulWidget {
  const ServerNativeMonitorTab({super.key});

  @override
  State<ServerNativeMonitorTab> createState() => _ServerNativeMonitorTabState();
}

class _ServerNativeMonitorTabState extends State<ServerNativeMonitorTab> {
  static const Duration _errorDisplayDelay = Duration(minutes: 1);

  Timer? _timer;
  bool _loading = false;
  bool _firstLoad = true;
  int _refreshCountdown = 3;
  String? _error;
  DateTime? _errorStartedAt;
  Map<String, dynamic>? _snapshot;
  final Set<int> _pendingDeviceIds = {};
  final Map<String, Object?> _observedServerDeviceVersions = {};
  final Map<String, String> _serverDeviceDisplayNames = {};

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
        _errorStartedAt = null;
        _firstLoad = false;
        _refreshCountdown = 3;
      });
      unawaited(_recordObservedDevicesFromSnapshot(_devices));
    } catch (e) {
      if (!mounted) return;
      final now = DateTime.now();
      final errorStartedAt = _errorStartedAt ?? now;
      final shouldDisplayError =
          now.difference(errorStartedAt) >= _errorDisplayDelay;
      setState(() {
        _errorStartedAt = errorStartedAt;
        _error = shouldDisplayError ? e.toString() : null;
        _firstLoad = false;
      });
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _recordObservedDevicesFromSnapshot(
    List<Map<String, dynamic>> devices,
  ) async {
    final api = _api;
    final storage = GetIt.I<ConfigStorageProvider>();
    final resolvedNames = <String, String>{};
    for (final device in devices) {
      final deviceCode = _safeInt(device['DeviceCode']);
      if (deviceCode > 0) {
        final displayName = _serverDeviceConfigName(device, deviceCode);
        if (displayName.isNotEmpty) {
          resolvedNames[_serverDeviceCardIdentity(device)] = displayName;
        }
        await storage.recordObservedDevice(
          deviceCode: deviceCode,
          deviceName: displayName,
          unitCode: _safeInt(device['UnitCode']),
          source: 'monitorBoardServer',
        );
        continue;
      }

      final identity = _serverDeviceCardIdentity(device);
      final version = _serverDeviceDataVersion(device);
      if (_observedServerDeviceVersions[identity] == version) {
        continue;
      }
      _observedServerDeviceVersions[identity] = version;
      final history = await _serverDeviceSelectedSessionData(api, device);
      final displayName = _latestParsedDeviceName(history.data);
      if (displayName.isNotEmpty) {
        resolvedNames[identity] = displayName;
      }
    }
    if (!mounted || resolvedNames.isEmpty) return;
    var changed = false;
    resolvedNames.forEach((identity, name) {
      if (_serverDeviceDisplayNames[identity] != name) changed = true;
    });
    if (changed) {
      setState(() => _serverDeviceDisplayNames.addAll(resolvedNames));
    }
  }

  String _displayNameForDevice(Map<String, dynamic> device) {
    final cached =
        _serverDeviceDisplayNames[_serverDeviceCardIdentity(device)]?.trim();
    if (cached != null && cached.isNotEmpty) return cached;
    final codeName = _serverDeviceConfigName(
      device,
      _safeInt(device['DeviceCode']),
      fallback: device['Name']?.toString() ?? '',
    );
    if (codeName.isNotEmpty) return codeName;
    return _serverDevicePresentedName(device);
  }

  Map<String, dynamic> _deviceWithDisplayName(Map<String, dynamic> device) {
    return {
      ...device,
      '_DisplayName': _displayNameForDevice(device),
    };
  }

  Future<void> _bindRelay() async {
    final lang = context.read<DownloadLanguageProvider>();
    final binding = await showDialog<({String name, String hardwareId})>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        builder: (context, nameController) => TextEditingControllerHost(
          builder: (context, hardwareController) => AlertDialog(
            title: Text(lang.translate('mb_server.bind_device')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                        labelText: lang.translate('mb_server.device_name'))),
                TextField(
                    controller: hardwareController,
                    decoration: InputDecoration(
                        labelText: lang.translate('mb_server.hardware_id'))),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(lang.translate('common.cancel'))),
              FilledButton(
                  onPressed: () => Navigator.pop(
                        context,
                        (
                          name: nameController.text.trim(),
                          hardwareId: hardwareController.text.trim(),
                        ),
                      ),
                  child: Text(lang.translate('mb_server.bind'))),
            ],
          ),
        ),
      ),
    );
    if (binding == null || !mounted) return;
    try {
      await _api.bindRelay(hardwareId: binding.hardwareId, name: binding.name);
      if (!mounted) return;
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
    String? validationError;
    final login = await showDialog<String>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        builder: (context, loginController) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(lang.translate('mb_server.share_device')),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: loginController,
                      onChanged: (_) => setDialogState(() {
                            validationError = null;
                          }),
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
                            validationError = null;
                            if (value == true) {
                              selected.add(id);
                            } else {
                              selected.remove(id);
                            }
                          }),
                          title: Text(device['Name']?.toString() ?? '-'),
                          subtitle: Text(
                              device['BusinessDeviceId']?.toString() ?? ''),
                        );
                      }).toList(),
                    ),
                  ),
                  if (validationError != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        validationError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(lang.translate('common.cancel'))),
              FilledButton(
                  onPressed: () {
                    final error = loginController.text.trim().isEmpty
                        ? lang.translate('mb_server.enter_recipient_account')
                        : selected.isEmpty
                            ? lang.translate('mb_server.select_share_device')
                            : null;
                    if (error != null) {
                      setDialogState(() {
                        validationError = error;
                      });
                      return;
                    }
                    Navigator.pop(context, loginController.text.trim());
                  },
                  child: Text(lang.translate('mb_server.send_invitation'))),
            ],
          ),
        ),
      ),
    );
    if (login == null || !mounted) return;
    try {
      final msg = await _api.share(selected.toList(), login);
      if (!mounted) return;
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
        builder: (context) {
          if (list.isEmpty) {
            return SafeArea(
              child: SizedBox(
                height: 220,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      lang.translate('mb_server.no_share_invitations'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, index) {
              final item = list[index];
              final pending = item['Status'] == 'pending';
              return ListTile(
                title: Text(item['DeviceName']?.toString() ?? '-'),
                subtitle: Text(
                    '${lang.translate('mb_server.from')}: ${item['FromLoginName'] ?? '-'}\n${lang.translate('common.status')}: ${item['Status']}  ${lang.translate('mb_server.time')}: ${item['Time'] ?? ''}'),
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
          );
        },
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
    final code = await showDialog<String>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        builder: (context, controller) => AlertDialog(
          title: Text(
            '${lang.translate('mb_server.activate')} ${_serverDevicePresentedName(device)}',
          ),
          content: needsCode
              ? TextField(
                  controller: controller,
                  decoration: InputDecoration(
                      labelText: lang.translate('mb_server.activation_code')))
              : Text(lang.translate('mb_server.free_activation_hint')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(lang.translate('common.cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(context, controller.text.trim()),
                child: Text(lang.translate('mb_server.activate'))),
          ],
        ),
      ),
    );
    if (code == null || !mounted) return;
    try {
      final msg = await _api.activate(device['BusinessDeviceId'].toString(),
          cardCode: code);
      if (!mounted) return;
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

  Future<void> _startMeasurement(Map<String, dynamic> device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final deviceId = device['DeviceId'] as int;
    final activation =
        (device['Activation'] as Map?)?.cast<String, dynamic>() ?? const {};
    if (activation['IsActive'] != true) {
      _snack(lang.translate('mb_server.please_activate_first'));
      return;
    }
    if (_pendingDeviceIds.contains(deviceId)) return;
    setState(() => _pendingDeviceIds.add(deviceId));
    try {
      await _api.startMeasurement(deviceId);
      await _reload();
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _pendingDeviceIds.remove(deviceId));
    }
  }

  Future<void> _pauseMeasurement(Map<String, dynamic> device) async {
    final deviceId = device['DeviceId'] as int;
    final sessionId =
        ((device['ActiveMeasurement'] as Map?)?['SessionId'] as num?)?.toInt();
    if (sessionId == null) return;
    if (_pendingDeviceIds.contains(deviceId)) return;
    setState(() => _pendingDeviceIds.add(deviceId));
    try {
      await _api.pauseMeasurement(sessionId);
      await _reload();
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _pendingDeviceIds.remove(deviceId));
    }
  }

  Future<void> _resumeMeasurement(Map<String, dynamic> device) async {
    final deviceId = device['DeviceId'] as int;
    final sessionId =
        ((device['ActiveMeasurement'] as Map?)?['SessionId'] as num?)?.toInt();
    if (sessionId == null) return;
    if (_pendingDeviceIds.contains(deviceId)) return;
    setState(() => _pendingDeviceIds.add(deviceId));
    try {
      await _api.resumeMeasurement(sessionId);
      await _reload();
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _pendingDeviceIds.remove(deviceId));
    }
  }

  Future<void> _finishMeasurement(Map<String, dynamic> device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final deviceId = device['DeviceId'] as int;
    final active =
        (device['ActiveMeasurement'] as Map?)?.cast<String, dynamic>();
    final sessionId = (active?['SessionId'] as num?)?.toInt();
    if (sessionId == null) return;
    if (_pendingDeviceIds.contains(deviceId)) return;
    setState(() => _pendingDeviceIds.add(deviceId));
    try {
      if (active?['Status'] != 'ended') {
        final result = await _api.finishMeasurement(sessionId);
        if (result['NoData'] == true || result['Status'] == 'discarded') {
          _snack(lang.translate('mb_server.no_data_no_report'));
          await _reload();
          return;
        }
        await _reload();
      }
      if (!mounted) return;
      await _saveOrDiscardMeasurement(sessionId);
    } catch (e) {
      _snack(e.toString());
      await _reload(silent: true);
    } finally {
      if (mounted) setState(() => _pendingDeviceIds.remove(deviceId));
    }
  }

  Future<void> _saveOrDiscardMeasurement(int sessionId) async {
    final lang = context.read<DownloadLanguageProvider>();
    final result = await showDialog<({String action, String name})>(
      context: context,
      barrierDismissible: false,
      builder: (context) => TextEditingControllerHost(
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('mb_server.save_measurement_report')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
                labelText: lang.translate('mb_server.report_name')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'discard', name: controller.text),
              ),
              child: Text(lang.translate('mb_server.discard_save')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'save', name: controller.text),
              ),
              child: Text(lang.translate('common.save')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final action = result?.action;
    if (action == 'discard') {
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('mb_server.confirm_discard_title')),
          content: Text(lang.translate('mb_server.confirm_discard_content')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('mb_server.confirm_discard')),
            ),
          ],
        ),
      );
      if (confirm == true) {
        _snack(await _api.discardMeasurement(sessionId));
        await _reload();
      }
      return;
    }
    if (action == 'save') {
      final reportName = result!.name.trim();
      if (reportName.isEmpty) {
        _snack(lang.translate('mb_server.enter_report_name'));
        return;
      }
      await _api.saveMeasurement(sessionId, reportName);
      _snack(lang.translate('mb_server.report_saved'));
      await _reload();
    }
  }

  Future<void> _showReports(Map<String, dynamic> device) async {
    final title = _serverDevicePresentedName(device);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(title.isNotEmpty
                ? title
                : context
                    .read<DownloadLanguageProvider>()
                    .translate('mb_server.measurement_reports')),
          ),
          body: MonitorBoardReportWidget.serverReports(
            serverDevice: device,
            api: _api,
          ),
        ),
      ),
    );
    await _reload();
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
                : isDesktopGridPlatform
                    ? AdaptiveDeviceGrid<Map<String, dynamic>>(
                        items: _devices,
                        storageKey: 'remote_collection',
                        keyOf: (device) =>
                            (device['DeviceId'] ?? device['Id']).toString(),
                        cardBuilder: (context, rawDevice, index) {
                          final device = _deviceWithDisplayName(rawDevice);
                          final title = _serverDevicePresentedName(device);
                          return _DeviceCard(
                            device: device,
                            api: _api,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: Text(
                                      title.isNotEmpty
                                          ? title
                                          : lang.translate(
                                              'mb_server.measurement_reports'),
                                    ),
                                  ),
                                  body: MonitorBoardReportWidget.serverReports(
                                    serverDevice: device,
                                    api: _api,
                                  ),
                                ),
                              ),
                            ),
                            onActivate: () => _activate(device),
                            onUnbind: () => _unbind(device),
                            onStartMeasurement: () => _startMeasurement(device),
                            onPauseMeasurement: () => _pauseMeasurement(device),
                            onResumeMeasurement: () =>
                                _resumeMeasurement(device),
                            onFinishMeasurement: () =>
                                _finishMeasurement(device),
                            onReports: () => _showReports(device),
                            isBusy: _pendingDeviceIds.contains(
                              device['DeviceId'] as int,
                            ),
                            onActivationRecords: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ActivationRecordsPage(
                                  device: device,
                                  api: _api,
                                ),
                              ),
                            ),
                          );
                        },
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _devices.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final device =
                              _deviceWithDisplayName(_devices[index]);
                          final title = _serverDevicePresentedName(device);
                          return _DeviceCard(
                            device: device,
                            api: _api,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: Text(
                                      title.isNotEmpty
                                          ? title
                                          : lang.translate(
                                              'mb_server.measurement_reports'),
                                    ),
                                  ),
                                  body: MonitorBoardReportWidget.serverReports(
                                    serverDevice: device,
                                    api: _api,
                                  ),
                                ),
                              ),
                            ),
                            onActivate: () => _activate(device),
                            onUnbind: () => _unbind(device),
                            onStartMeasurement: () => _startMeasurement(device),
                            onPauseMeasurement: () => _pauseMeasurement(device),
                            onResumeMeasurement: () =>
                                _resumeMeasurement(device),
                            onFinishMeasurement: () =>
                                _finishMeasurement(device),
                            onReports: () => _showReports(device),
                            isBusy: _pendingDeviceIds.contains(
                              device['DeviceId'] as int,
                            ),
                            onActivationRecords: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ActivationRecordsPage(
                                  device: device,
                                  api: _api,
                                ),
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

  Widget _buildToolbar() {
    final lang = context.read<DownloadLanguageProvider>();
    final serverTime = _formatDateTimeText(_snapshot?['ServerTime']);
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
                      (serverTime == '-' ? '' : '  $serverTime'),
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
  final MonitorBoardApi api;
  final VoidCallback onTap;
  final VoidCallback onActivate;
  final VoidCallback onUnbind;
  final VoidCallback onActivationRecords;
  final VoidCallback onStartMeasurement;
  final VoidCallback onPauseMeasurement;
  final VoidCallback onResumeMeasurement;
  final VoidCallback onFinishMeasurement;
  final VoidCallback onReports;
  final bool isBusy;

  const _DeviceCard(
      {required this.device,
      required this.api,
      required this.onTap,
      required this.onActivate,
      required this.onUnbind,
      required this.onActivationRecords,
      required this.onStartMeasurement,
      required this.onPauseMeasurement,
      required this.onResumeMeasurement,
      required this.onFinishMeasurement,
      required this.onReports,
      this.isBusy = false});

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final active = ((device['Activation'] as Map?)?['IsActive'] == true);
    final online = device['IsOnline'] == true;
    final measurement =
        (device['ActiveMeasurement'] as Map?)?.cast<String, dynamic>();
    final measurementStatus = measurement?['Status']?.toString() ?? 'idle';
    // 修改时间：2026-07-07  修改原因：远程采集页会显示本地采集设备同步上来的实时数据，
    // 这类会话的暂停、继续、保存/放弃必须回到本地采集入口处理，避免用户在远程采集中误操作本地采集中的会话。
    final isLocalActiveMeasurement = measurement != null &&
        measurementStatus != 'idle' &&
        ((measurement['SourceType']?.toString().toLowerCase() == 'local') ||
            (device['SourceType']?.toString().toLowerCase() == 'local'));
    final configName = _serverDeviceConfigTitle(device);
    final deviceName = _serverDeviceObservedName(device);
    final deviceId = _serverDeviceFooterId(device);
    final realtimeValueText = _valueText(device['ShowValue']);
    final realtimeValue = _safeDouble(device['ShowValue']);
    return MonitorBoardDataCard(
      key: ValueKey(_serverDeviceCardIdentity(device)),
      id: 'server_${device['DeviceId']}',
      title: configName.isNotEmpty ? configName : '-',
      subtitle:
          '${lang.translate('mb_server.device_name')}: ${deviceName.isNotEmpty ? deviceName : '-'}  ${lang.translate('mb_server.recent')}: ${_formatDateTimeText(device['LastDataTime'])}',
      online: online,
      receiving: measurementStatus == 'running',
      realtimeValueText: realtimeValueText == '-' ? null : realtimeValueText,
      realtimeValue: realtimeValue,
      realtimeDeviceCode: _safeInt(device['DeviceCode']),
      data: const [],
      onTap: onTap,
      loadHistory: () => _serverDeviceSelectedSessionData(api, device),
      historyVersion: _serverDeviceDataVersion(device),
      trailing: PopupMenuButton<String>(
        tooltip: lang.translate('mb_server.device_operations'),
        onSelected: (value) {
          if (value == 'activate') onActivate();
          if (value == 'activationRecords') onActivationRecords();
          if (value == 'reports') onReports();
          if (value == 'unbind') onUnbind();
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'activate',
            child: Text(active
                ? lang.translate('mb_server.renew_activate')
                : lang.translate('mb_server.activate')),
          ),
          PopupMenuItem(
            value: 'activationRecords',
            child: Text(lang.translate('mb_server.activation_records')),
          ),
          PopupMenuItem(
            value: 'reports',
            child: Text(lang.translate('mb_server.measurement_reports')),
          ),
          PopupMenuItem(
            value: 'unbind',
            child: Text(lang.translate('mb_server.unbind')),
          ),
        ],
      ),
      actions: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (isLocalActiveMeasurement)
            _LocalActiveMeasurementNotice(
              text: lang.translate('mb_server.local_active_display_only'),
            )
          else if (measurementStatus == 'idle')
            OutlinedButton.icon(
              onPressed: isBusy ? null : onStartMeasurement,
              icon: isBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow),
              label: Text(lang.translate('mb_server.start_measurement')),
            )
          else if (measurementStatus == 'running') ...[
            OutlinedButton.icon(
              onPressed: isBusy ? null : onPauseMeasurement,
              icon: const Icon(Icons.pause),
              label: Text(lang.translate('mb_server.pause')),
            ),
            OutlinedButton.icon(
              onPressed: isBusy ? null : onFinishMeasurement,
              icon: const Icon(Icons.stop_circle_outlined),
              label: Text(lang.translate('mb_server.finish')),
            ),
          ] else if (measurementStatus == 'paused') ...[
            OutlinedButton.icon(
              onPressed: isBusy ? null : onResumeMeasurement,
              icon: const Icon(Icons.play_arrow),
              label: Text(lang.translate('mb_server.resume')),
            ),
            OutlinedButton.icon(
              onPressed: isBusy ? null : onFinishMeasurement,
              icon: const Icon(Icons.stop_circle_outlined),
              label: Text(lang.translate('mb_server.finish')),
            ),
          ] else if (measurementStatus == 'ended')
            OutlinedButton.icon(
              onPressed: isBusy ? null : onFinishMeasurement,
              icon: const Icon(Icons.save_outlined),
              label: Text(lang.translate('mb_server.save_or_discard')),
            ),
          if (!isLocalActiveMeasurement)
            OutlinedButton.icon(
              onPressed: onReports,
              icon: const Icon(Icons.assignment_outlined),
              label: Text(lang.translate('mb_server.reports')),
            ),
        ],
      ),
      footer: lang
          .translate('mb_server.business_device_id')
          .replaceAll('{id}', deviceId.isNotEmpty ? deviceId : '-'),
    );
  }
}

class _LocalActiveMeasurementNotice extends StatelessWidget {
  final String text;

  const _LocalActiveMeasurementNotice({required this.text});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.visibility_outlined,
            size: 18,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              softWrap: true,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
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

class DeviceReportsPage extends StatefulWidget {
  final Map<String, dynamic> device;
  final MonitorBoardApi api;

  const DeviceReportsPage({super.key, required this.device, required this.api});

  @override
  State<DeviceReportsPage> createState() => _DeviceReportsPageState();
}

class _DeviceReportsPageState extends State<DeviceReportsPage> {
  static const int _perPage = 20;

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  late Map<String, dynamic> _device;
  List<Map<String, dynamic>> _reports = const [];
  int _page = 1;
  int _pages = 1;
  int _total = 0;
  bool _filtersExpanded = false;
  final TextEditingController _keywordCtrl = TextEditingController();
  final TextEditingController _startCtrl = TextEditingController();
  final TextEditingController _endCtrl = TextEditingController();

  int get _deviceId => widget.device['DeviceId'] as int;

  @override
  void initState() {
    super.initState();
    _device = Map<String, dynamic>.from(widget.device);
    _reload();
  }

  @override
  void dispose() {
    _keywordCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload({bool reset = true}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _page = 1;
      });
    }
    try {
      final snapshotData = await widget.api.snapshot();
      final snapshot = (snapshotData['Data'] as Map).cast<String, dynamic>();
      final devices = ((snapshot['Devices'] as List?) ?? const [])
          .cast<Map<String, dynamic>>();
      final current = devices.cast<Map<String, dynamic>?>().firstWhere(
            (item) => item?['DeviceId'] == _deviceId,
            orElse: () => null,
          );
      final reports = await widget.api.reportsPaged(
        _deviceId,
        page: 1,
        perPage: _perPage,
        keyword: _keywordCtrl.text.trim(),
        start: _startCtrl.text.trim(),
        end: _endCtrl.text.trim(),
      );
      if (!mounted) return;
      final rows =
          ((reports['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      setState(() {
        if (current != null) _device = Map<String, dynamic>.from(current);
        _reports = rows;
        _total =
            int.tryParse('${reports['Total'] ?? rows.length}') ?? rows.length;
        _pages = int.tryParse('${reports['Pages'] ?? 1}') ?? 1;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _page >= _pages) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final reports = await widget.api.reportsPaged(
        _deviceId,
        page: nextPage,
        perPage: _perPage,
        keyword: _keywordCtrl.text.trim(),
        start: _startCtrl.text.trim(),
        end: _endCtrl.text.trim(),
      );
      if (!mounted) return;
      final rows =
          ((reports['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      setState(() {
        _reports = [..._reports, ...rows];
        _page = nextPage;
        _total = int.tryParse('${reports['Total'] ?? _total}') ?? _total;
        _pages = int.tryParse('${reports['Pages'] ?? _pages}') ?? _pages;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(controller.text) ?? now;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );
    if (selected == null) return;
    controller.text =
        '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}';
  }

  Future<void> _openCurrentMeasurement() async {
    final active =
        (_device['ActiveMeasurement'] as Map?)?.cast<String, dynamic>();
    final sessionId = (active?['SessionId'] as num?)?.toInt();
    if (active == null || sessionId == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ServerReportDetailPage(
          report: active,
          device: _device,
          api: widget.api,
          saved: false,
          deviceId: _deviceId,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _openReport(Map<String, dynamic> report) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ServerReportDetailPage(
          report: report,
          device: _device,
          api: widget.api,
          saved: true,
          deviceId: _deviceId,
        ),
      ),
    );
  }

  Future<void> _exportReport(Map<String, dynamic> report) async {
    final sessionId = (report['SessionId'] as num?)?.toInt();
    if (sessionId == null) return;
    final uri = widget.api.exportUri(_deviceId, sessionId: sessionId);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _saveReport(Map<String, dynamic> report) async {
    final lang = context.read<DownloadLanguageProvider>();
    final sessionId = (report['SessionId'] as num?)?.toInt();
    if (sessionId == null) return;
    await _saveMonitorBoardExportCsv(
      context: context,
      api: widget.api,
      deviceId: _deviceId,
      sessionId: sessionId,
      suggestedName: report['ReportName']?.toString() ??
          lang.translate('mb_server.measurement_report'),
    );
  }

  Future<void> _renameReport(Map<String, dynamic> report) async {
    final lang = context.read<DownloadLanguageProvider>();
    final sessionId = (report['SessionId'] as num?)?.toInt();
    if (sessionId == null) return;
    final name = await showDialog<String>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        initialText: report['ReportName']?.toString() ?? '',
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('mb_server.edit_report')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
                labelText: lang.translate('mb_server.report_name')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: Text(lang.translate('common.save')),
            ),
          ],
        ),
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    await widget.api.updateReport(sessionId, name);
    if (!mounted) return;
    await _reload();
  }

  Future<void> _deleteReport(Map<String, dynamic> report) async {
    final lang = context.read<DownloadLanguageProvider>();
    final sessionId = (report['SessionId'] as num?)?.toInt();
    if (sessionId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('mb_server.delete_report_title')),
        content: Text(lang.translate('mb_server.delete_report_content')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(lang.translate('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(lang.translate('common.delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.api.deleteReport(sessionId);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final active =
        (_device['ActiveMeasurement'] as Map?)?.cast<String, dynamic>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_device['Name']?.toString() ??
            lang.translate('mb_server.measurement_reports')),
        actions: [
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _reload(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildFilters(context),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            if (active != null) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.monitor_heart_outlined),
                  title: Text(
                      lang.translate('mb_server.current_measurement_detail')),
                  subtitle: Text(
                      '${lang.translate('common.status')}: ${active['Status'] ?? '-'}  ${lang.translate('mb_server.record_count').replaceAll('{count}', '${active['PacketCount'] ?? 0}')}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openCurrentMeasurement,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    lang.translate('mb_server.measurement_reports'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                    lang
                        .translate('mb_server.total_count')
                        .replaceAll('{count}', '$_total'),
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 8),
            if (_reports.isEmpty && !_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                    child: Text(
                        lang.translate('mb_server.no_measurement_reports'))),
              )
            else
              ..._reports.map(
                (report) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(report['ReportName']?.toString() ?? '-'),
                    subtitle: Text(
                      '${lang.translate('mb_server.record_count').replaceAll('{count}', '${report['PacketCount'] ?? 0}')}  ${lang.translate('mb_server.saved_at')}: ${_formatDateTimeText(report['SavedAt'])}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'open') _openReport(report);
                        if (value == 'export') _exportReport(report);
                        if (value == 'save') _saveReport(report);
                        if (value == 'edit') _renameReport(report);
                        if (value == 'delete') _deleteReport(report);
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'open',
                          child: Text(lang.translate('common.view')),
                        ),
                        PopupMenuItem(
                          value: 'export',
                          child: Text(lang.translate('common.export')),
                        ),
                        PopupMenuItem(
                          value: 'save',
                          child: Text(lang.translate('common.save')),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(lang.translate('common.edit')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(lang.translate('common.delete')),
                        ),
                      ],
                    ),
                    onTap: () => _openReport(report),
                  ),
                ),
              ),
            if (_loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_page < _pages)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: TextButton.icon(
                    onPressed: _loadMore,
                    icon: const Icon(Icons.expand_more),
                    label: Text(lang.translate('mb_server.load_more')),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.filter_list),
            title: Text(lang.translate('mb_server.filter_conditions')),
            trailing: Icon(
              _filtersExpanded
                  ? Icons.keyboard_arrow_up
                  : Icons.keyboard_arrow_down,
            ),
            onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
          ),
          if (_filtersExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _startCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.date_range),
                            labelText: lang.translate('mb_server.start_time'),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onTap: () => _pickDate(_startCtrl),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _endCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.event_available),
                            labelText: lang.translate('mb_server.end_time'),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onTap: () => _pickDate(_endCtrl),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _keywordCtrl,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: lang.translate('mb_server.report_name'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _reload(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _keywordCtrl.clear();
                            _startCtrl.clear();
                            _endCtrl.clear();
                            _reload();
                          },
                          icon: const Icon(Icons.clear),
                          label: Text(lang.translate('common.clear')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _reload(),
                          icon: const Icon(Icons.search),
                          label: Text(lang.translate('common.search')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ServerReportDetailPage extends StatefulWidget {
  final Map<String, dynamic> report;
  final Map<String, dynamic> device;
  final MonitorBoardApi api;
  final bool saved;
  final int deviceId;

  const ServerReportDetailPage({
    super.key,
    required this.report,
    required this.device,
    required this.api,
    this.saved = true,
    required this.deviceId,
  });

  @override
  State<ServerReportDetailPage> createState() => _ServerReportDetailPageState();
}

class _ServerReportDetailPageState extends State<ServerReportDetailPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _detail;

  int get _sessionId => (widget.report['SessionId'] as num).toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final reportStatus = widget.report['ReportStatus']?.toString();
      final reportVersion = _safeInt(widget.report['ReportVersion']);
      final Map<String, dynamic> data;
      if (widget.saved && reportStatus == 'READY' && reportVersion > 0) {
        final rows =
            await MeasurementReportCacheService(widget.api).readMeasurementRows(
          sessionId: _sessionId,
          streamId: widget.deviceId,
        );
        data = {
          'Success': true,
          'Report': widget.report,
          'Data': rows,
          'ChartPoints': rows,
          'Total': _safeInt(widget.report['RecordCount']),
          'Storage': 'local_sqlite',
        };
      } else {
        if (widget.saved) {
          data = await widget.api.reportDetail(_sessionId);
        } else {
          // 修改时间：2026-07-15  修改原因：“当前测量”详情与
          // 远程采集主卡片必须使用同一个手机端完整会话口径，
          // 避免详情页又回退到 Redis 60 秒窗口的最大/最小/平均值。
          final service = MeasurementLiveSyncService(widget.api);
          final clientInstanceId = await _loadMeasurementClientInstanceId();
          await service.syncUntilCaughtUp(
            sessionId: _sessionId,
            consumerDeviceId: widget.api.userProvider.userCode ?? 'client',
            clientInstanceId: clientInstanceId,
            streamIds: [widget.deviceId],
          );
          final rows = await service.readRecent(
            sessionId: _sessionId,
            streamId: widget.deviceId,
          );
          final stats = await service.readStats(
            sessionId: _sessionId,
            streamId: widget.deviceId,
          );
          data = {
            'Success': true,
            'Report': {
              ...widget.report,
              'PacketCount': stats.count,
              'RecordCount': stats.count,
              'MinValue': stats.min,
              'MaxValue': stats.max,
              'AvgValue': stats.avg,
              'DecimalPlaces': stats.decimalPlaces,
            },
            'Data': rows,
            'ChartPoints': rows,
            'Total': stats.count,
            'Storage': 'local_live_sqlite',
          };
        }
      }
      final detail = await _hydrateReportDetailIfTruncated(data);
      unawaited(_recordObservedDeviceFromDetail(detail));
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _recordObservedDeviceFromDetail(
    Map<String, dynamic> detail,
  ) async {
    final rows = ((detail['ChartPoints'] as List?) ??
            (detail['Data'] as List?) ??
            const [])
        .cast<Map<String, dynamic>>();
    if (rows.isEmpty) return;
    final row = rows.first;
    final deviceCode = _safeInt(row['DeviceCode']);
    if (deviceCode < 0) return;
    final report =
        (detail['Report'] as Map?)?.cast<String, dynamic>() ?? widget.report;
    await GetIt.I<ConfigStorageProvider>().recordObservedDevice(
      deviceCode: deviceCode,
      deviceName: _serverDeviceConfigName(report, deviceCode),
      unitCode: _safeInt(row['UnitCode']),
      source: 'monitorBoardServer',
    );
  }

  Future<Map<String, dynamic>> _hydrateReportDetailIfTruncated(
    Map<String, dynamic> data,
  ) async {
    if (data['Storage'] == 'local_sqlite' ||
        data['Storage'] == 'local_live_sqlite') {
      return data;
    }
    final report =
        (data['Report'] as Map?)?.cast<String, dynamic>() ?? widget.report;
    final rows =
        ((data['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final points = ((data['ChartPoints'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    final expectedCount = _safeInt(report['PacketCount'] ?? data['Total']);
    if (expectedCount <= math.max(rows.length, points.length) ||
        expectedCount <= 1) {
      return data;
    }

    final limit = math.min(math.max(expectedCount, 200), 5000);
    final history = await widget.api.history(
      widget.deviceId,
      offset: 0,
      limit: limit,
      start: _queryDateTimeText(report['StartedAt']),
      end: _queryDateTimeText(report['EndedAt'] ?? report['SavedAt']),
    );
    final historyRows = ((history['ChartPoints'] as List?) ??
            (history['Data'] as List?) ??
            const [])
        .cast<Map<String, dynamic>>();
    if (historyRows.length <= math.max(rows.length, points.length)) {
      return data;
    }
    return {
      ...data,
      'Data': historyRows,
      'ChartPoints': historyRows,
    };
  }

  Future<void> _saveReport() async {
    final lang = context.read<DownloadLanguageProvider>();
    final report =
        (_detail?['Report'] as Map?)?.cast<String, dynamic>() ?? widget.report;
    await _saveMonitorBoardExportCsv(
      context: context,
      api: widget.api,
      deviceId: widget.deviceId,
      sessionId: _sessionId,
      suggestedName: report['ReportName']?.toString() ??
          lang.translate('mb_server.measurement_report'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final report =
        (_detail?['Report'] as Map?)?.cast<String, dynamic>() ?? widget.report;
    final detailRows =
        ((_detail?['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final chartRows = ((_detail?['ChartPoints'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    // 修改时间：2026-07-11  修改原因：部分远程报告接口只返回 ChartPoints，
    // 统一数据卡必须选择实际有数据且更完整的集合，否则实时值和历史记录会显示为空。
    final rows = chartRows.length > detailRows.length ? chartRows : detailRows;
    final parsedRows = rows
        .map((row) => _serverHistoryRowToParsed(widget.device, row))
        .whereType<ParsedData>()
        .toList(growable: false);
    final reportName = report['ReportName']?.toString() ?? '';
    final fallbackTitle = widget.saved
        ? lang.translate('mb_server.measurement_report')
        : lang.translate('mb_server.current_measurement');
    return Scaffold(
      appBar: AppBar(
        title: Text(reportName.isNotEmpty ? reportName : fallbackTitle),
        actions: [
          if (widget.saved)
            IconButton(
              onPressed: () => launchUrl(
                widget.api.exportUri(widget.deviceId, sessionId: _sessionId),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.download),
            ),
          if (widget.saved)
            IconButton(
              onPressed: _saveReport,
              icon: const Icon(Icons.save_alt),
            ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: ListView(
        children: [
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          // 修改时间：2026-07-11  修改原因：数据报告中的远程采集详情需与
          // 远程采集实时页及本地采集报告共用数据卡，统一设备名称、实时值、
          // 最大/最小/平均值、记录数、历史记录和历史曲线的展示与交互。
          if (!_loading || parsedRows.isNotEmpty)
            MonitorBoardDataCard(
              id: 'server_report_${widget.deviceId}_$_sessionId',
              title: reportName.isNotEmpty ? reportName : fallbackTitle,
              subtitle: _serverReportDetailSubtitle(widget.device, report),
              online: false,
              data: parsedRows,
              stats: _serverReportStats(report, parsedRows),
              loadHistory: () async =>
                  MonitorBoardHistoryResult(data: parsedRows),
            ),
        ],
      ),
    );
  }
}

String _serverReportDetailSubtitle(
  Map<String, dynamic> device,
  Map<String, dynamic> report,
) {
  final deviceCode = _safeInt(report['DeviceCode'] ?? device['DeviceCode']);
  final deviceName = _serverDeviceConfigName(device, deviceCode);
  final timeRange =
      '${_formatDateTimeText(report['StartedAt'])} - ${_formatDateTimeText(report['EndedAt'] ?? report['SavedAt'])}';
  return deviceName.isEmpty ? timeRange : '$deviceName  $timeRange';
}

MonitorBoardStats? _serverReportStats(
  Map<String, dynamic> report,
  List<ParsedData> rows,
) {
  if (rows.isEmpty && _safeInt(report['PacketCount']) <= 0) return null;
  final fallback = rows.isEmpty ? null : _statsForServerReportRows(rows);
  return MonitorBoardStats(
    min: _safeDouble(report['MinValue']) ?? fallback?.min,
    max: _safeDouble(report['MaxValue']) ?? fallback?.max,
    avg: _safeDouble(report['AvgValue']) ?? fallback?.avg,
    count: _safeInt(report['PacketCount']) > 0
        ? _safeInt(report['PacketCount'])
        : fallback?.count,
    decimalPlaces:
        rows.isEmpty ? 2 : rows.last.nDecimalPlaces.clamp(0, 6).toInt(),
  );
}

MonitorBoardStats _statsForServerReportRows(List<ParsedData> rows) {
  final values = rows.map((row) => row.dValue).toList(growable: false);
  return MonitorBoardStats(
    min: values.reduce(math.min),
    max: values.reduce(math.max),
    avg: values.reduce((a, b) => a + b) / values.length,
    count: values.length,
    decimalPlaces: rows.last.nDecimalPlaces.clamp(0, 6).toInt(),
  );
}

class _DeviceDetailPageState extends State<DeviceDetailPage> {
  static const int _initialHistoryLimit = 20;
  static const int _nextHistoryLimit = 50;

  Timer? _summaryTimer;
  late final ScrollController _scrollController;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMoreHistory = true;
  String? _error;
  late Map<String, dynamic> _device;
  List<Map<String, dynamic>> _rows = const [];
  int _historyTotal = 0;
  int _historyOffset = 0;
  String? _clientInstanceId;
  MeasurementLocalStats? _localStats;

  int get _deviceId => widget.device['DeviceId'] as int;

  @override
  void initState() {
    super.initState();
    _device = Map<String, dynamic>.from(widget.device);
    _scrollController = ScrollController()..addListener(_maybeLoadMoreHistory);
    _reloadHistory();
    _summaryTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) _syncAndRefresh();
    });
  }

  Future<void> _syncAndRefresh() async {
    await _refreshDeviceSummary();
    final active =
        (_device['ActiveMeasurement'] as Map?)?.cast<String, dynamic>();
    final sessionId = _safeInt(active?['SessionId']);
    if (sessionId <= 0) return;
    try {
      _clientInstanceId ??= await _loadMeasurementClientInstanceId();
      final service = MeasurementLiveSyncService(widget.api);
      await service.syncUntilCaughtUp(
        sessionId: sessionId,
        consumerDeviceId: widget.api.userProvider.userCode ?? 'client',
        clientInstanceId: _clientInstanceId!,
        streamIds: [_deviceId],
      );
      final rows = await service.readRecent(
        sessionId: sessionId,
        streamId: _deviceId,
      );
      final localStats = await service.readStats(
        sessionId: sessionId,
        streamId: _deviceId,
      );
      if (!mounted) return;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(rows.reversed);
        // 修改时间：2026-07-15  修改原因：详情页的记录数和
        // 最大/最小/平均值统一使用手机端已按 Seq 同步的整次会话，
        // 不再混用服务端 Redis 最近 60 秒窗口的统计值。
        _localStats = localStats;
        _historyTotal = localStats.count;
        _historyOffset = rows.length;
        _hasMoreHistory = _historyOffset < _historyTotal;
      });
    } catch (_) {
      // 保留上次已提交到本地 SQLite 的数据，下一轮继续按游标重试。
    }
  }

  @override
  void dispose() {
    _summaryTimer?.cancel();
    _scrollController.dispose();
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

  void _maybeLoadMoreHistory() {
    if (!_scrollController.hasClients || _loading || _loadingMore) return;
    if (!_hasMoreHistory) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      _loadMoreHistory();
    }
  }

  Future<void> _reloadHistory() async {
    setState(() => _loading = true);
    try {
      await _refreshDeviceSummary();
      final data = await widget.api.history(
        _deviceId,
        offset: 0,
        limit: _initialHistoryLimit,
      );
      if (!mounted) return;
      final rows =
          ((data['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final total = int.tryParse('${data['Total'] ?? 0}') ?? rows.length;
      setState(() {
        _rows = rows;
        _historyTotal = total;
        _historyOffset = rows.length;
        _hasMoreHistory = _historyOffset < _historyTotal;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMoreHistory() async {
    if (!_hasMoreHistory || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final data = await widget.api.history(
        _deviceId,
        offset: _historyOffset,
        limit: _nextHistoryLimit,
      );
      if (!mounted) return;
      final newRows =
          ((data['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final total = int.tryParse('${data['Total'] ?? _historyTotal}') ??
          (_historyTotal == 0
              ? _historyOffset + newRows.length
              : _historyTotal);
      setState(() {
        _rows = [..._rows, ...newRows];
        _historyTotal = total;
        _historyOffset = _rows.length;
        _hasMoreHistory = newRows.isNotEmpty && _historyOffset < _historyTotal;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingMore = false);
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

  Future<void> _save() async {
    final lang = context.read<DownloadLanguageProvider>();
    await _saveMonitorBoardExportCsv(
      context: context,
      api: widget.api,
      deviceId: _deviceId,
      suggestedName: _device['Name']?.toString() ??
          lang.translate('mb_server.device_detail'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_device['Name']?.toString() ??
            lang.translate('mb_server.device_detail')),
        actions: [
          IconButton(
              onPressed: _reloadHistory, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: _export, icon: const Icon(Icons.download)),
          IconButton(onPressed: _save, icon: const Icon(Icons.save_alt)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reloadHistory,
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.all(16),
          children: [
            _buildSummary(),
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            Text(lang.translate('mb_server.history_records'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _buildHistoryTable(),
            const SizedBox(height: 8),
            if (_loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_hasMoreHistory)
              Center(
                child: TextButton.icon(
                  onPressed: _loadMoreHistory,
                  icon: const Icon(Icons.expand_more),
                  label: Text(lang.translate('mb_server.load_more')),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    final lang = context.read<DownloadLanguageProvider>();
    final stats = _localStats;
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
                    _valueText(_device['ShowValue']),
                    emphasized: true),
                _MetricItem(lang.translate('mb_server.max_value'),
                    _valueText(stats?.max ?? _device['MaxValue'])),
                _MetricItem(lang.translate('mb_server.min_value'),
                    _valueText(stats?.min ?? _device['MinValue'])),
                _MetricItem(lang.translate('mb_server.avg_value'),
                    _valueText(stats?.avg ?? _device['AvgValue'])),
                _MetricItem(lang.translate('mb_server.total_packets'),
                    '${stats?.count ?? _device['TotalPackets'] ?? 0}',
                    emphasized: true),
                _MetricItem(lang.translate('mb_server.last_data_time'),
                    _formatDateTimeText(_device['LastDataTime']),
                    compact: true),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTable() {
    final lang = context.read<DownloadLanguageProvider>();
    if (_rows.isEmpty && !_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          lang.translate('mb_server.no_history_records'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 42,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 48,
          columns: [
            DataColumn(label: Text(lang.translate('mb_server.history_time'))),
            DataColumn(label: Text(lang.translate('mb_server.history_value'))),
            DataColumn(label: Text(lang.translate('mb_server.device_code'))),
            DataColumn(label: Text(lang.translate('mb_server.unit_code'))),
          ],
          rows: _rows
              .map(
                (row) => DataRow(
                  cells: [
                    DataCell(Text(
                        _formatDateTimeText(row['TimeIso'] ?? row['Time']))),
                    DataCell(Text(row['ShowValue']?.toString() ?? '-')),
                    DataCell(Text(row['DeviceCode']?.toString() ?? '-')),
                    DataCell(Text(row['UnitCode']?.toString() ?? '-')),
                  ],
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

class ActivationRecordsPage extends StatefulWidget {
  final Map<String, dynamic> device;
  final MonitorBoardApi api;

  const ActivationRecordsPage({
    super.key,
    required this.device,
    required this.api,
  });

  @override
  State<ActivationRecordsPage> createState() => _ActivationRecordsPageState();
}

class _ActivationRecordsPageState extends State<ActivationRecordsPage> {
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  final List<Map<String, dynamic>> _records = [];
  int _page = 1;
  int _pages = 1;

  int get _deviceId => widget.device['DeviceId'] as int;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.activationRecords(_deviceId, page: 1);
      if (!mounted) return;
      final records =
          ((data['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      setState(() {
        _records
          ..clear()
          ..addAll(records);
        _page = 1;
        _pages = int.tryParse('${data['Pages'] ?? 1}') ?? 1;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _page >= _pages) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final data =
          await widget.api.activationRecords(_deviceId, page: nextPage);
      if (!mounted) return;
      final records =
          ((data['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      setState(() {
        _records.addAll(records);
        _page = nextPage;
        _pages = int.tryParse('${data['Pages'] ?? _pages}') ?? _pages;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('mb_server.activation_records')),
        actions: [
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _records.length + 2,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index == 0) {
              final deviceName = _serverDevicePresentedName(widget.device);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    deviceName.isNotEmpty ? deviceName : '-',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${lang.translate('mb_server.device_name')}: ${deviceName.isNotEmpty ? deviceName : '-'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_loading) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.red)),
                    ),
                  if (!_loading && _records.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                          lang.translate('mb_server.no_activation_records')),
                    ),
                ],
              );
            }

            final recordIndex = index - 1;
            if (recordIndex >= _records.length) {
              if (_page < _pages) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: _loadingMore
                        ? const CircularProgressIndicator()
                        : TextButton.icon(
                            onPressed: _loadMore,
                            icon: const Icon(Icons.expand_more),
                            label: Text(lang.translate('mb_server.load_more')),
                          ),
                  ),
                );
              }
              return const SizedBox(height: 16);
            }

            final record = _records[recordIndex];
            return ListTile(
              dense: true,
              leading: const Icon(Icons.key_outlined),
              title: Text(
                '${record['ActivationTypeLabel'] ?? '-'} · ${record['DurationDays'] ?? 0} ${lang.translate('mb_server.days')}',
              ),
              subtitle: Text(
                '${lang.translate('mb_server.activation_time')}: ${_formatDateTimeText(record['ActionTime'])}\n'
                '${lang.translate('mb_server.expire_before')}: ${_formatDateTimeText(record['StartDate'])}  '
                '${lang.translate('mb_server.expire_after')}: ${_formatDateTimeText(record['EndDate'])}\n'
                '${lang.translate('mb_server.card_type')}: ${record['CardType'] ?? '-'}  '
                '${lang.translate('mb_server.operator')}: ${record['Operator'] ?? '-'}',
              ),
              isThreeLine: true,
            );
          },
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

String? _queryDateTimeText(dynamic value) {
  final text = value?.toString() ?? '';
  if (text.isEmpty || text == 'null') return null;
  final parsed = DateTime.tryParse(text);
  return parsed?.toIso8601String() ?? text;
}

String _valueText(dynamic value) {
  final text = value?.toString() ?? '';
  return text.isEmpty || text == 'null' ? '-' : text;
}

String _serverDeviceCardIdentity(Map<String, dynamic> device) {
  final deviceId = device['DeviceId']?.toString() ?? '';
  return 'server_$deviceId';
}

String _serverDevicePresentedName(Map<String, dynamic> device) {
  final configName = _serverDeviceConfigTitle(device);
  if (configName.isNotEmpty) return configName;
  for (final key in const ['_DisplayName', 'DeviceName']) {
    final value = device[key]?.toString().trim() ?? '';
    if (value.isNotEmpty && value != 'null') return value;
  }
  return '';
}

String _serverDeviceConfigTitle(Map<String, dynamic> device) {
  for (final key in const [
    'Name',
    'BusinessDeviceId',
    'HardwareId',
    'DeviceId'
  ]) {
    final value = device[key]?.toString().trim() ?? '';
    if (value.isNotEmpty && value != 'null') return value;
  }
  return '';
}

String _serverDeviceObservedName(Map<String, dynamic> device) {
  final configName = _serverDeviceConfigTitle(device);
  for (final key in const ['_DisplayName', 'DeviceName']) {
    final value = device[key]?.toString().trim() ?? '';
    if (value.isNotEmpty && value != 'null' && value != configName) {
      return value;
    }
  }
  final code = _safeInt(device['DeviceCode']);
  if (code <= 0) return '';
  final value = _serverDeviceConfigName(device, code, fallback: '').trim();
  if (value.isEmpty || value == configName) return '';
  return value;
}

String _serverDeviceFooterId(Map<String, dynamic> device) {
  for (final key in const ['BusinessDeviceId', 'HardwareId', 'DeviceId']) {
    final value = device[key]?.toString().trim() ?? '';
    if (value.isNotEmpty && value != 'null') return value;
  }
  return '';
}

String _latestParsedDeviceName(List<ParsedData> rows) {
  for (final row in rows.reversed) {
    final name = row.deviceName.trim();
    if (name.isNotEmpty) return name;
  }
  return '';
}

String _serverDeviceDataVersion(Map<String, dynamic> device) {
  final deviceId = device['DeviceId']?.toString() ?? '';
  final active = (device['ActiveMeasurement'] as Map?)?.cast<String, dynamic>();
  final activeSessionId =
      active?['SessionId']?.toString() ?? active?['SessionUid']?.toString();
  if (activeSessionId != null &&
      activeSessionId.isNotEmpty &&
      activeSessionId != 'null') {
    final packetCount = active?['PacketCount']?.toString() ?? '';
    final status = active?['Status']?.toString() ?? '';
    return 'server_${deviceId}_active_${activeSessionId}_${status}_$packetCount';
  }
  final lastDataTime = device['LastDataTime']?.toString() ?? '';
  final packetCount =
      (device['TotalPackets'] ?? device['PacketCount'])?.toString() ?? '';
  return 'server_${deviceId}_latest_${lastDataTime}_$packetCount';
}

double? _safeDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  final text = value.toString().trim();
  if (text.isEmpty || text == 'null' || text == '-') return null;
  final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(text);
  return match == null ? null : double.tryParse(match.group(0)!);
}

int _safeInt(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? 0;
}

Future<MonitorBoardHistoryResult> _serverDeviceSelectedSessionData(
  MonitorBoardApi api,
  Map<String, dynamic> device,
) async {
  final active = (device['ActiveMeasurement'] as Map?)?.cast<String, dynamic>();
  final activeSessionId = (active?['SessionId'] as num?)?.toInt();
  final deviceId = (device['DeviceId'] as num?)?.toInt();
  if (activeSessionId != null && deviceId != null) {
    // 修改时间：2026-07-15  修改原因：ActiveMeasurement 中的
    // ChartPoints/Data 是 Redis 最近 60 秒窗口，设备每 5~6 秒上报时
    // 只有约 10/11 条。手机端现在按 Seq 将服务端会话 SQLite 增量
    // 转发数据同步到本地 SQLite，展示只取最近数据，统计聚合全部已同步数据。
    final service = MeasurementLiveSyncService(api);
    final clientInstanceId = await _loadMeasurementClientInstanceId();
    await service.syncUntilCaughtUp(
      sessionId: activeSessionId,
      consumerDeviceId: api.userProvider.userCode ?? 'client',
      clientInstanceId: clientInstanceId,
      streamIds: [deviceId],
    );
    final rows = await service.readRecent(
      sessionId: activeSessionId,
      streamId: deviceId,
    );
    final localStats = await service.readStats(
      sessionId: activeSessionId,
      streamId: deviceId,
    );
    final parsedRows = rows
        .map((row) => _serverHistoryRowToParsed(device, row))
        .whereType<ParsedData>()
        .toList(growable: false);
    return MonitorBoardHistoryResult(
      data: parsedRows,
      stats: MonitorBoardStats(
        min: localStats.min,
        max: localStats.max,
        avg: localStats.avg,
        count: localStats.count,
        decimalPlaces: localStats.decimalPlaces,
      ),
    );
  }
  if (active?['IsLive'] == true) {
    final rows = ((active?['ChartPoints'] as List?) ??
            (active?['Data'] as List?) ??
            const [])
        .cast<Map<String, dynamic>>();
    return MonitorBoardHistoryResult(
        data: rows
            .map((row) => _serverHistoryRowToParsed(device, row))
            .whereType<ParsedData>()
            .toList());
  }
  Map<String, dynamic>? detail;

  if (activeSessionId != null) {
    detail = await api.measurementDetail(activeSessionId);
  } else {
    if (deviceId == null) {
      return const MonitorBoardHistoryResult(data: []);
    }
    final reports = await api.reports(deviceId, page: 1, perPage: 1);
    final latest = reports.isEmpty ? null : reports.first;
    final sessionId = (latest?['SessionId'] as num?)?.toInt();
    if (sessionId == null) {
      return const MonitorBoardHistoryResult(data: []);
    }
    detail = await api.reportDetail(sessionId);
  }

  final rows = ((detail['ChartPoints'] as List?) ??
          (detail['Data'] as List?) ??
          const [])
      .cast<Map<String, dynamic>>();
  final parsedRows = rows
      .map((row) => _serverHistoryRowToParsed(device, row))
      .whereType<ParsedData>()
      .toList();
  final report =
      (detail['Report'] as Map?)?.cast<String, dynamic>() ?? const {};
  return MonitorBoardHistoryResult(
    data: parsedRows,
    stats: _serverReportStats(report, parsedRows),
  );
}

ParsedData? _serverHistoryRowToParsed(
  Map<String, dynamic> device,
  Map<String, dynamic> row,
) {
  final value = _safeDouble(row['Value'] ?? row['ShowValue']);
  if (value == null) return null;
  final timestamp = DateTime.tryParse(
        row['TimeIso']?.toString() ?? row['Time']?.toString() ?? '',
      ) ??
      DateTime.now();
  final parsed = ParsedData(
    deviceId: device['HardwareId']?.toString() ??
        device['BusinessDeviceId']?.toString() ??
        '${device['DeviceId']}',
    connectionId: 'server_${device['DeviceId']}',
    mtypeCode: _safeInt(row['DeviceCode'] ?? device['DeviceCode']),
    dtypeCode: _safeInt(row['UnitCode'] ?? device['UnitCode']),
    dValue: value,
    strValue: _displayNumberText(row['ShowValue'], value),
    nDecimalPlaces: _decimalPlacesFromText(row['ShowValue']) ?? 2,
    timestamp: timestamp,
  );
  _decorateParsedFromServer(parsed, device, row['ShowValue']);
  unawaited(GetIt.I<ConfigStorageProvider>().recordObservedDevice(
    deviceCode: parsed.mtypeCode,
    deviceName: parsed.deviceName,
    unitCode: parsed.dtypeCode,
    unitName: parsed.unitName,
    source: 'monitorBoardServer',
  ));
  return parsed;
}

void _decorateParsedFromServer(
  ParsedData parsed,
  Map<String, dynamic> device,
  dynamic showValue,
) {
  final valueUnit = _unitFromShowValue(showValue);
  final lang = GetIt.I<DownloadLanguageProvider>();
  final config = GetIt.I<DownloadConfigProvider>();
  parsed.deviceName = _serverDeviceConfigName(
    device,
    parsed.mtypeCode,
    fallback: lang.translate('mb_server.server_connection_default'),
  );
  parsed.showName = parsed.deviceName;
  // 修改时间：2026-07-10  修改原因：远程历史记录必须与本地采集使用同一份配置语义；
  // 单位取配置 unit 的 name 字段，材料取 material 字段，不能再用“服务器数据”或数值后缀冒充材料。
  parsed.unitName = config.getUniteName(
    parsed.mtypeCode,
    parsed.dtypeCode,
    valueUnit,
  );
  parsed.material = config.getMaterialName(
    parsed.mtypeCode,
    parsed.dtypeCode,
    '',
  );
  parsed.deviceGroupId =
      '${parsed.connectionId}_${parsed.mtypeCode}_${parsed.dtypeCode}';
}

String _serverDeviceConfigName(
  Map<String, dynamic> device,
  int deviceCode, {
  String fallback = '',
}) {
  final defaultName = device['DeviceName']?.toString().trim().isNotEmpty == true
      ? device['DeviceName'].toString()
      : device['Name']?.toString() ?? fallback;
  try {
    return GetIt.I<DownloadConfigProvider>()
        .getDeviceName(deviceCode, defaultName)
        .trim();
  } catch (_) {
    return defaultName.trim();
  }
}

String _displayNumberText(dynamic showValue, double value) {
  final text = showValue?.toString().trim() ?? '';
  final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(text);
  return match?.group(0) ?? value.toString();
}

String _unitFromShowValue(dynamic showValue) {
  final text = showValue?.toString().trim() ?? '';
  if (text.isEmpty) return '';
  final numeric = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(text);
  if (numeric == null) return '';
  return text.substring(numeric.end).trim();
}

int? _decimalPlacesFromText(dynamic value) {
  final text = value?.toString() ?? '';
  final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(text);
  if (match == null) return null;
  final number = match.group(0)!;
  final dot = number.indexOf('.');
  return dot < 0 ? 0 : number.length - dot - 1;
}
