import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/presentation/common/widgets/text_editing_controller_host.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/monitor_board_data_card.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/server_native_tab.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:solutionltcontrol/services/export/report_excel_export_service.dart';
import 'package:solutionltcontrol/services/export/report_export_loading.dart';
import 'package:solutionltcontrol/services/sync/monitor_board_report_sync_service.dart';
import 'package:solutionltcontrol/services/report/measurement_report_cache_service.dart';

import '../report_sync_visibility.dart';

enum _BoardReportSource { local, server }

class MonitorBoardReportWidget extends StatefulWidget {
  final String? localConfigId;
  final String? localConfigName;
  final Map<String, dynamic>? serverDevice;
  final MonitorBoardApi? api;
  final bool localOnly;
  final bool serverOnly;
  final String? serverCacheCategory;

  const MonitorBoardReportWidget({super.key})
      : localConfigId = null,
        localConfigName = null,
        serverDevice = null,
        api = null,
        localOnly = false,
        serverOnly = false,
        serverCacheCategory = null;

  const MonitorBoardReportWidget.localAll({super.key})
      : localConfigId = null,
        localConfigName = null,
        serverDevice = null,
        api = null,
        localOnly = true,
        serverOnly = false,
        serverCacheCategory = null;

  const MonitorBoardReportWidget.serverAll({super.key})
      : localConfigId = null,
        localConfigName = null,
        serverDevice = null,
        api = null,
        localOnly = false,
        serverOnly = true,
        serverCacheCategory = null;

  const MonitorBoardReportWidget.serverCache({
    super.key,
    required this.serverCacheCategory,
  })  : localConfigId = null,
        localConfigName = null,
        serverDevice = null,
        api = null,
        localOnly = false,
        serverOnly = true;

  const MonitorBoardReportWidget.localReports({
    super.key,
    required this.localConfigId,
    this.localConfigName,
  })  : serverDevice = null,
        api = null,
        localOnly = true,
        serverOnly = false,
        serverCacheCategory = null;

  const MonitorBoardReportWidget.serverReports({
    super.key,
    required this.serverDevice,
    required this.api,
  })  : localConfigId = null,
        localConfigName = null,
        localOnly = false,
        serverOnly = true,
        serverCacheCategory = null;

  @override
  State<MonitorBoardReportWidget> createState() =>
      _MonitorBoardReportWidgetState();
}

class _MonitorBoardReportWidgetState extends State<MonitorBoardReportWidget> {
  final TextEditingController _keywordCtrl = TextEditingController();
  final TextEditingController _startCtrl = TextEditingController();
  final TextEditingController _endCtrl = TextEditingController();
  bool _filtersExpanded = false;
  bool _loading = false;
  bool _uploadingUnsynced = false;
  String _uploadProgressMessage = '';
  String? _error;
  late _BoardReportSource _source;
  List<_BoardReportItem> _items = const [];
  final Set<String> _selectedIds = {};

  AppDatabase get _database => GetIt.I<AppDatabase>();
  MonitorBoardApi get _api =>
      widget.api ?? MonitorBoardApi(GetIt.I<UserProvider>());
  bool get _singleLocal => widget.localConfigId?.isNotEmpty == true;
  bool get _sourceLocked => widget.localOnly || widget.serverOnly;

  @override
  void initState() {
    super.initState();
    _source = widget.serverOnly
        ? _BoardReportSource.server
        : _BoardReportSource.local;
    _reload();
  }

  @override
  void dispose() {
    _keywordCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final results = <_BoardReportItem>[];
      if (_source == _BoardReportSource.local && !widget.serverOnly) {
        results.addAll(await _loadLocalReports());
      }
      if (_source == _BoardReportSource.server && !widget.localOnly) {
        results.addAll(await _loadServerReports());
      }
      results.sort((a, b) {
        final at = a.time ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bt = b.time ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bt.compareTo(at);
      });
      if (!mounted) return;
      setState(() {
        _items = results;
        _selectedIds.clear();
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _items = const [];
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<List<_BoardReportItem>> _loadLocalReports() async {
    final lang = context.read<DownloadLanguageProvider>();
    final localRelayName = lang.translate('mb.local.local_relay_default_name');
    final configs = _singleLocal
        ? [
            {
              'id': widget.localConfigId,
              'name': widget.localConfigName ?? localRelayName,
            }
          ]
        : await _database.getMonitorBoardLocalRelayConfigs(
            userCode: context.read<UserProvider>().isLoggedIn
                ? context.read<UserProvider>().userCode
                : null,
          );
    final names = {
      for (final row in configs)
        row['id']?.toString() ?? '': row['name']?.toString() ?? localRelayName
    };
    final keyword = _keywordCtrl.text.trim();
    final start = DateTime.tryParse(_startCtrl.text);
    final end = DateTime.tryParse(_endCtrl.text)
        ?.add(const Duration(days: 1))
        .subtract(const Duration(seconds: 1));
    final items = <_BoardReportItem>[];
    for (final config in configs) {
      final configId = config['id']?.toString() ?? '';
      if (configId.isEmpty) continue;
      final reports =
          await _database.getMonitorBoardLocalRelayReports(configId);
      for (final report in reports) {
        final title = report['reportName']?.toString() ?? '-';
        final time = DateTime.tryParse(report['endedAt']?.toString() ?? '') ??
            DateTime.tryParse(report['createdAt']?.toString() ?? '');
        if (keyword.isNotEmpty && !title.contains(keyword)) continue;
        if (start != null && time != null && time.isBefore(start)) continue;
        if (end != null && time != null && time.isAfter(end)) continue;
        final fallbackName = names[configId] ?? localRelayName;
        final deviceName = await _localReportDeviceName(
          configId,
          fallbackName,
          reportId: report['id']?.toString(),
        );
        items.add(
          _BoardReportItem.local(
            report: report,
            configId: configId,
            deviceName: deviceName,
            title: title,
            time: time,
          ),
        );
      }
    }
    return items;
  }

  Future<List<_BoardReportItem>> _loadServerReports() async {
    final lang = context.read<DownloadLanguageProvider>();
    final user = context.read<UserProvider>();
    final config = context.read<UserConfigProvider>();
    if (!user.isLoggedIn || (user.token ?? '').isEmpty) {
      throw Exception(lang.translate('mb_server_web.please_login_first'));
    }
    if (!config.getEnableServerMonitorDevices()) {
      throw Exception(lang.translate('mb_server.enable_server_devices_first'));
    }
    final syncEnabled = await config.getSyncData();
    if (!syncEnabled) {
      throw Exception(lang.translate('mb_server.sync_disabled_message'));
    }
    if (widget.serverCacheCategory != null) {
      final userCode = user.userCode?.trim() ?? '';
      final cacheRows = await _database.getServerReportCache(
        userCode: userCode,
        category: widget.serverCacheCategory!,
      );
      final keyword = _keywordCtrl.text.trim().toLowerCase();
      final start = DateTime.tryParse(_startCtrl.text);
      final end = DateTime.tryParse(_endCtrl.text)
          ?.add(const Duration(days: 1))
          .subtract(const Duration(seconds: 1));
      final items = <_BoardReportItem>[];
      for (final cacheRow in cacheRows) {
        final summaryValue = jsonDecode(
          cacheRow['summaryJson']?.toString() ?? '{}',
        );
        final detailValue = jsonDecode(
          cacheRow['detailJson']?.toString() ?? '{}',
        );
        if (summaryValue is! Map || detailValue is! Map) continue;
        final report = Map<String, dynamic>.from(summaryValue);
        final detail = Map<String, dynamic>.from(detailValue);
        final deviceValue = report.remove('Device');
        final device = deviceValue is Map
            ? Map<String, dynamic>.from(deviceValue)
            : <String, dynamic>{};
        report['_cacheDetail'] = detail;
        final title = cacheRow['title']?.toString() ?? '-';
        final time = DateTime.tryParse(
          cacheRow['reportTime']?.toString() ?? '',
        );
        if (keyword.isNotEmpty && !title.toLowerCase().contains(keyword)) {
          continue;
        }
        if (start != null && time != null && time.isBefore(start)) continue;
        if (end != null && time != null && time.isAfter(end)) continue;
        items.add(_BoardReportItem.server(
          report: report,
          device: device,
          defaultDeviceName:
              lang.translate('mb_server.server_connection_default'),
          title: title,
          time: time,
        ));
      }
      return items;
    }
    final devices = widget.serverDevice == null
        ? (((await _api.snapshot())['Data'] as Map)
                .cast<String, dynamic>()['Devices'] as List? ??
            const [])
        : [widget.serverDevice!];
    final items = <_BoardReportItem>[];
    for (final device in devices.cast<Map<String, dynamic>>()) {
      final deviceId = (device['DeviceId'] as num?)?.toInt();
      if (deviceId == null) continue;
      final reports = await _api.reportsPaged(
        deviceId,
        page: 1,
        perPage: 100,
        keyword: _keywordCtrl.text.trim(),
        start: _startCtrl.text.trim(),
        end: _endCtrl.text.trim(),
      );
      final rows =
          ((reports['Data'] as List?) ?? const []).cast<Map<String, dynamic>>();
      for (final report in rows) {
        final title = report['ReportName']?.toString() ?? '-';
        items.add(
          _BoardReportItem.server(
            report: report,
            device: device,
            defaultDeviceName:
                lang.translate('mb_server.server_connection_default'),
            title: title,
            time: DateTime.tryParse(report['SavedAt']?.toString() ?? '') ??
                DateTime.tryParse(report['EndedAt']?.toString() ?? ''),
          ),
        );
      }
    }
    return items;
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(controller.text) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );
    if (selected == null) return;
    controller.text =
        '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}';
  }

  Future<void> _openItem(_BoardReportItem item) async {
    if (item.source == _BoardReportSource.server) {
      if (widget.serverCacheCategory != null) {
        final detail = item.report['_cacheDetail'];
        final rows = detail is Map
            ? ((detail['Data'] as List?) ?? const [])
                .whereType<Map>()
                .map((row) => _serverPacketRowToParsed(
                      Map<String, dynamic>.from(row),
                      item.deviceName,
                      item.device?['DeviceId']?.toString() ?? '',
                    ))
                .toList(growable: false)
            : const <ParsedData>[];
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => _LocalBoardReportDetailPage(
              title: item.title,
              deviceName: item.deviceName,
              data: rows,
            ),
          ),
        );
        return;
      }
      final deviceId = (item.device?['DeviceId'] as num?)?.toInt();
      if (deviceId == null) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => ServerReportDetailPage(
            report: item.report,
            device: item.device!,
            api: _api,
            saved: true,
            deviceId: deviceId,
          ),
        ),
      );
      return;
    }
    final rows = await _database.getMonitorBoardLocalRelayPackets(
      item.configId!,
      reportId: item.id,
      limit: 5000,
    );
    final data = rows
        .map(
          (row) => _localPacketRowToParsed(
            row,
            item.deviceName,
          ),
        )
        .toList();
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _LocalBoardReportDetailPage(
          title: item.title,
          deviceName: item.deviceName,
          data: data,
        ),
      ),
    );
  }

  Future<void> _renameItem(_BoardReportItem item) async {
    final lang = context.read<DownloadLanguageProvider>();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        initialText: item.title,
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('mb_report.edit_report')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: lang.translate('mb_server.report_name'),
            ),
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
    if (item.source == _BoardReportSource.server) {
      if (widget.serverCacheCategory != null) return;
      await _api.updateReport(int.parse(item.id), name);
    } else {
      await _database.insertMonitorBoardLocalRelayReport({
        ...item.report,
        'reportName': name,
      });
    }
    if (!mounted) return;
    await _reload();
  }

  Future<void> _deleteItem(_BoardReportItem item) async {
    final lang = context.read<DownloadLanguageProvider>();
    final userCode = context.read<UserProvider>().userCode?.trim() ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('report.confirm_delete')),
        content: Text(lang.translate('report.confirm_delete_single')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(lang.translate('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(lang.translate('report.delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (item.source == _BoardReportSource.server) {
      await _api.deleteReport(int.parse(item.id));
      if (widget.serverCacheCategory != null) {
        await MeasurementReportCacheService(_api).remove(int.parse(item.id));
        await _database.deleteServerReportCacheItems(
          userCode: userCode,
          category: widget.serverCacheCategory!,
          serverIds: [item.id],
        );
      }
    } else {
      await _database.deleteMonitorBoardLocalRelayReport(item.id);
    }
    await _reload();
  }

  String _itemKey(_BoardReportItem item) => '${item.source.name}:${item.id}';

  List<_BoardReportItem> get _selectedItems => _items
      .where((item) => _selectedIds.contains(_itemKey(item)))
      .toList(growable: false);

  void _resetFilters() {
    _keywordCtrl.clear();
    _startCtrl.clear();
    _endCtrl.clear();
    _reload();
  }

  Future<void> _deleteSelected() async {
    final lang = context.read<DownloadLanguageProvider>();
    final userCode = context.read<UserProvider>().userCode?.trim() ?? '';
    final items = _selectedItems;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(lang.translate('report.please_select_data_to_delete'))),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('report.confirm_delete')),
        content: Text(
          lang
              .translate('report.confirm_delete_selected')
              .replaceAll('{count}', '${items.length}'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(lang.translate('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(lang.translate('report.delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    for (final item in items) {
      if (item.source == _BoardReportSource.server) {
        await _api.deleteReport(int.parse(item.id));
        if (widget.serverCacheCategory != null) {
          await MeasurementReportCacheService(_api).remove(int.parse(item.id));
          await _database.deleteServerReportCacheItems(
            userCode: userCode,
            category: widget.serverCacheCategory!,
            serverIds: [item.id],
          );
        }
      } else {
        await _database.deleteMonitorBoardLocalRelayReport(item.id);
      }
    }
    await _reload();
  }

  Future<void> _shareItem(_BoardReportItem item) async {
    await _exportItems([item]);
  }

  Future<void> _saveItem(_BoardReportItem item) async {
    await _saveItems([item]);
  }

  Future<void> _exportSelected() async {
    final lang = context.read<DownloadLanguageProvider>();
    final items = _selectedItems.isEmpty ? _items : _selectedItems;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }
    await _exportItems(items);
  }

  Future<void> _saveSelected() async {
    final lang = context.read<DownloadLanguageProvider>();
    final items = _selectedItems.isEmpty ? _items : _selectedItems;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }
    await _saveItems(items);
  }

  Future<void> _uploadUnsyncedLocalReports() async {
    if (_uploadingUnsynced) return;
    final user = context.read<UserProvider>();
    final lang = context.read<DownloadLanguageProvider>();
    final userCode = user.userCode?.trim() ?? '';
    if (!user.isLoggedIn || userCode.isEmpty) return;
    if (!await context.read<UserConfigProvider>().getSyncData()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('sync.enable_required'))),
      );
      return;
    }

    setState(() {
      _uploadingUnsynced = true;
      _uploadProgressMessage = lang.translate('report.sync.uploading_unsynced');
    });
    try {
      final result = await MonitorBoardReportSyncService(
        database: _database,
        api: _api,
      ).uploadUnsynced(
        userCode: userCode,
        onProgress: (deviceName) {
          if (!mounted) return;
          setState(() {
            _uploadProgressMessage =
                '${lang.translate('report.sync.uploading_unsynced')} $deviceName';
          });
        },
      );
      if (!mounted) return;
      final failureDetail =
          (result.lastError ?? '').contains('DEVICE_MEMBERSHIP_REQUIRED')
              ? lang.translate('mb.local.sync_activate_hint')
              : result.lastError ?? '';
      final message = result.success
          ? '${lang.translate('sync.upload_completed')}: ${result.uploadedReports} ${lang.translate('records')}'
          : '${lang.translate('sync.partial_upload_failed')}: $failureDetail';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: result.success ? Colors.green : Colors.red,
        ),
      );
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.translate('report.sync.upload_failed_prefix')}: $error',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _uploadingUnsynced = false;
          _uploadProgressMessage = '';
        });
      }
    }
  }

  Future<void> _exportItems(List<_BoardReportItem> items) async {
    final lang = context.read<DownloadLanguageProvider>();
    try {
      final bytes = await runWithReportExportLoading(context, () async {
        final rows = await _buildExportRows(items);
        return ReportExcelExportService.build(rows);
      });
      final directory = await getApplicationDocumentsDirectory();
      final path =
          '${directory.path}/monitor_board_reports_${DateTime.now().millisecondsSinceEpoch}.xlsx';
      await File(path).writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await ShareUtils.shareXFiles(
        context,
        [XFile(path)],
        subject: lang.translate('mb_server.measurement_reports'),
        text: lang
            .translate('report.export_count_message')
            .replaceAll('{count}', '${items.length}'),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${lang.translate('report.export_failed_prefix')}: $e'),
        ));
      }
    }
  }

  Future<void> _saveItems(List<_BoardReportItem> items) async {
    final lang = context.read<DownloadLanguageProvider>();
    final data = await runWithReportExportLoading(context, () async {
      final rows = await _buildExportRows(items);
      return ReportExcelExportService.build(rows);
    });
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    String? outputFile = await FilePicker.platform.saveFile(
      dialogTitle: lang.translate('common.save'),
      fileName: 'monitor_board_reports_$timestamp.xlsx',
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      bytes: data,
    );
    if (outputFile == null) return;
    if (!Platform.isAndroid && !Platform.isIOS) {
      if (!outputFile.toLowerCase().endsWith('.xlsx')) {
        outputFile = '$outputFile.xlsx';
      }
      await File(outputFile).writeAsBytes(data, flush: true);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(lang.translate('report.export_success'))),
    );
  }

  Future<List<ReportExcelRow>> _buildExportRows(
    List<_BoardReportItem> items,
  ) async {
    final result = <ReportExcelRow>[];
    for (final item in items) {
      if (item.source == _BoardReportSource.local) {
        final packets = await _database.getMonitorBoardLocalRelayPackets(
          item.configId!,
          reportId: item.id,
          limit: 1000000,
        );
        for (final packet in packets) {
          final parsed = _localPacketRowToParsed(
            packet,
            item.deviceName,
          );
          result.add(ReportExcelRow(
            unitCode: parsed.dtypeCode,
            device:
                parsed.deviceName.isEmpty ? item.deviceName : parsed.deviceName,
            generatedAt: parsed.timestamp,
            value: parsed.strValue,
            material: parsed.material,
            unit: parsed.unitName,
          ));
        }
      } else {
        final deviceId = (item.device?['DeviceId'] as num?)?.toInt();
        if (deviceId == null) continue;
        var offset = 0;
        const pageSize = 500;
        while (true) {
          final page = await _api.history(
            deviceId,
            sessionId: int.parse(item.id),
            offset: offset,
            limit: pageSize,
          );
          final packets = ((page['Data'] as List?) ?? const [])
              .cast<Map<String, dynamic>>();
          for (final packet in packets) {
            final deviceCode = _safeInt(packet['DeviceCode']);
            final unitCode = _safeInt(packet['UnitCode']);
            final unit = _localReportUnitName(deviceCode, unitCode);
            final material = _localReportMaterialName(deviceCode, unitCode);
            result.add(ReportExcelRow(
              unitCode: unitCode,
              device: _localReportDeviceConfigName(deviceCode, item.deviceName),
              generatedAt: DateTime.tryParse(packet['TimeIso']?.toString() ??
                  packet['Time']?.toString() ??
                  ''),
              value: packet['ShowValue']?.toString() ??
                  packet['Value']?.toString() ??
                  '',
              // 修改时间：2026-07-11  修改原因：远程采集 Excel 的材料列必须取
              // 配置 unit.material，不能再把 unit.name（例如 mil）同时写入单位和材料。
              material: material,
              unit: unit,
            ));
          }
          if (packets.length < pageSize) break;
          offset += packets.length;
        }
      }
    }
    return result;
  }

  String _sourceLabel(
    _BoardReportSource source,
    DownloadLanguageProvider lang,
  ) {
    return source == _BoardReportSource.server
        ? lang.translate('mb_server.server_data')
        : lang.translate('mb.local_connection');
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final lang = context.watch<DownloadLanguageProvider>();
    if (!user.isLoggedIn &&
        !widget.serverOnly &&
        _source != _BoardReportSource.local) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _source = _BoardReportSource.local);
        _reload();
      });
    }
    return Column(
      children: [
        _buildFilters(),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  lang
                      .translate('mb_server.total_count')
                      .replaceAll('{count}', '${_items.length}'),
                ),
              ),
              if (_selectedIds.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Chip(
                    label: Text(
                      lang
                          .translate('report.selected_count')
                          .replaceAll('{count}', '${_selectedIds.length}'),
                    ),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () => setState(_selectedIds.clear),
                  ),
                ),
              IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
            ],
          ),
        ),
        Expanded(
          child: _items.isEmpty && !_loading
              ? Center(
                  child:
                      Text(lang.translate('mb_server.no_measurement_reports')))
              : ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: _items.length,
                  itemBuilder: (context, index) => _buildItem(_items[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    final user = context.watch<UserProvider>();
    final lang = context.watch<DownloadLanguageProvider>();
    return Card(
      margin: const EdgeInsets.all(8),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.filter_list),
            title: Text(lang.translate('report.query_conditions')),
            trailing: Icon(
              _filtersExpanded
                  ? Icons.keyboard_arrow_up
                  : Icons.keyboard_arrow_down,
            ),
            onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
          ),
          if (_filtersExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                children: [
                  if (user.isLoggedIn && !_sourceLocked) ...[
                    SegmentedButton<_BoardReportSource>(
                      segments: [
                        ButtonSegment(
                          value: _BoardReportSource.local,
                          icon: const Icon(Icons.bluetooth),
                          label: Text(lang.translate('mb.local_connection')),
                        ),
                        ButtonSegment(
                          value: _BoardReportSource.server,
                          icon: const Icon(Icons.cloud_queue),
                          label: Text(lang.translate('mb_server.server_data')),
                        ),
                      ],
                      selected: {_source},
                      onSelectionChanged: (value) {
                        final next = value.first;
                        setState(() => _source = next);
                        if (next == _BoardReportSource.server &&
                            !context
                                .read<UserConfigProvider>()
                                .getEnableServerMonitorDevices()) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                lang.translate(
                                  'mb_server.sync_disabled_message',
                                ),
                              ),
                            ),
                          );
                        }
                        _reload();
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _startCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            labelText: lang.translate('report.start_time'),
                            prefixIcon: const Icon(Icons.date_range),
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
                            labelText: lang.translate('report.end_time'),
                            prefixIcon: const Icon(Icons.event_available),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onTap: () => _pickDate(_endCtrl),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _keywordCtrl,
                    decoration: InputDecoration(
                      labelText: lang.translate('mb_server.report_name'),
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _reload(),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _reload,
                        icon: const Icon(Icons.search, size: 18),
                        label: Text(lang.translate('report.search')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _resetFilters,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(lang.translate('report.reset')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _exportSelected,
                        icon: const Icon(Icons.download, size: 18),
                        label: Text(lang.translate('report.export')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _saveSelected,
                        icon: const Icon(Icons.save_alt, size: 18),
                        label: Text(lang.translate('common.save')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _deleteSelected,
                        icon: const Icon(Icons.delete, size: 18),
                        label: Text(lang.translate('report.delete')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                      ),
                      // 修改时间：2026-07-11  修改原因：数据报告的
                      // 本地采集子页需要与其他报告页一致提供手动补传；
                      // 该入口只在登录后显示，但不以同步开关控制显隐，
                      // 以便未启用时点击能明确提示用户先去个人中心启用。
                      if (_source == _BoardReportSource.local &&
                          shouldShowReportSyncButton(
                            isLoggedIn: user.isLoggedIn,
                            supportsServerSync: true,
                          ))
                        FilledButton.icon(
                          onPressed: _uploadingUnsynced
                              ? null
                              : _uploadUnsyncedLocalReports,
                          icon: _uploadingUnsynced
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.cloud_upload, size: 18),
                          label: Text(
                            lang.translate('report.sync.upload_unsynced'),
                          ),
                        ),
                    ],
                  ),
                  if (_uploadingUnsynced &&
                      _uploadProgressMessage.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _uploadProgressMessage,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildItem(_BoardReportItem item) {
    final lang = context.watch<DownloadLanguageProvider>();
    final selected = _selectedIds.contains(_itemKey(item));
    return Card(
      child: ListTile(
        leading: Checkbox(
          value: selected,
          onChanged: (value) {
            setState(() {
              if (value == true) {
                _selectedIds.add(_itemKey(item));
              } else {
                _selectedIds.remove(_itemKey(item));
              }
            });
          },
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            _buildReportSyncStatusIcon(item),
          ],
        ),
        subtitle: Text(
          '${item.deviceName}  ${lang.translate('mb_server.record_count').replaceAll('{count}', '${item.packetCount}')}\n${_formatTime(item.time)}  ${_sourceLabel(item.source, lang)}',
        ),
        isThreeLine: true,
        onTap: () => _openItem(item),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'open') _openItem(item);
            if (value == 'edit') _renameItem(item);
            if (value == 'share') _shareItem(item);
            if (value == 'save') _saveItem(item);
            if (value == 'delete') _deleteItem(item);
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'open',
              child: Row(
                children: [
                  const Icon(Icons.visibility, size: 18),
                  const SizedBox(width: 8),
                  Text(lang.translate('common.view')),
                ],
              ),
            ),
            if (item.source == _BoardReportSource.local)
              PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    const Icon(Icons.edit, size: 18),
                    const SizedBox(width: 8),
                    Text(lang.translate('common.edit')),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'share',
              child: Row(
                children: [
                  const Icon(Icons.share, size: 18),
                  const SizedBox(width: 8),
                  Text(lang.translate('common.share')),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'save',
              child: Row(
                children: [
                  const Icon(Icons.save_alt, size: 18),
                  const SizedBox(width: 8),
                  Text(lang.translate('common.save')),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  const Icon(Icons.delete, size: 18, color: Colors.red),
                  const SizedBox(width: 8),
                  Text(
                    lang.translate('report.delete'),
                    style: const TextStyle(color: Colors.red),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportSyncStatusIcon(_BoardReportItem item) {
    final lang = context.watch<DownloadLanguageProvider>();
    final isSynced = _isReportSynced(item);
    return Tooltip(
      message: lang.translate(
        isSynced ? 'report.sync_status.synced' : 'report.sync_status.unsynced',
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Icon(
          isSynced ? Icons.cloud_done : Icons.cloud_upload_outlined,
          size: 18,
          color: isSynced ? Colors.green : Colors.orange,
        ),
      ),
    );
  }

  bool _isReportSynced(_BoardReportItem item) {
    if (item.source == _BoardReportSource.server) return true;
    final status = item.report['syncStatus']?.toString().toLowerCase();
    return status == 'synced';
  }
}

class _BoardReportItem {
  final _BoardReportSource source;
  final String id;
  final String title;
  final String deviceName;
  final DateTime? time;
  final int packetCount;
  final String? configId;
  final Map<String, dynamic> report;
  final Map<String, dynamic>? device;

  const _BoardReportItem({
    required this.source,
    required this.id,
    required this.title,
    required this.deviceName,
    required this.time,
    required this.packetCount,
    required this.report,
    this.configId,
    this.device,
  });

  factory _BoardReportItem.local({
    required Map<String, dynamic> report,
    required String configId,
    required String deviceName,
    required String title,
    required DateTime? time,
  }) {
    return _BoardReportItem(
      source: _BoardReportSource.local,
      id: report['id']?.toString() ?? '',
      title: title,
      deviceName: deviceName,
      time: time,
      packetCount: _safeInt(report['packetCount']),
      report: report,
      configId: configId,
    );
  }

  factory _BoardReportItem.server({
    required Map<String, dynamic> report,
    required Map<String, dynamic> device,
    required String defaultDeviceName,
    required String title,
    required DateTime? time,
  }) {
    return _BoardReportItem(
      source: _BoardReportSource.server,
      id: '${report['SessionId']}',
      title: title,
      deviceName: _serverReportDeviceName(report, device, defaultDeviceName),
      time: time,
      packetCount: _safeInt(report['PacketCount']),
      report: report,
      device: device,
    );
  }
}

class _LocalBoardReportDetailPage extends StatelessWidget {
  final String title;
  final String deviceName;
  final List<ParsedData> data;

  const _LocalBoardReportDetailPage({
    required this.title,
    required this.deviceName,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        children: [
          MonitorBoardDataCard(
            id: 'report_$title',
            title: title,
            subtitle: deviceName,
            online: false,
            data: data,
            stats: _statsForData(data),
            loadHistory: () async => MonitorBoardHistoryResult(data: data),
          ),
        ],
      ),
    );
  }
}

ParsedData _localPacketRowToParsed(
  Map<String, dynamic> row,
  String deviceName,
) {
  final value = _safeDouble(row['parsedValue']) ?? 0;
  final decimalPlaces = _safeInt(row['decimalPlaces']);
  final deviceCode = _safeInt(row['deviceCode']);
  final unitCode = _safeInt(row['unitCode']);
  final parsedDeviceName = _localReportDeviceConfigName(
    deviceCode,
    deviceName,
  );
  final parsed = ParsedData(
    deviceId: row['configId']?.toString() ?? '',
    connectionId: 'local_${row['configId'] ?? ''}',
    mtypeCode: deviceCode,
    dtypeCode: unitCode,
    dValue: value,
    strValue: row['showValue']?.toString() ??
        value.toStringAsFixed(decimalPlaces.clamp(0, 6)),
    nDecimalPlaces: decimalPlaces,
    timestamp: DateTime.tryParse(row['measuredAt']?.toString() ?? '') ??
        DateTime.now(),
  );
  parsed.deviceName = parsedDeviceName;
  parsed.showName = deviceName;
  parsed.unitName = _localReportUnitName(deviceCode, unitCode);
  // 修改时间：2026-07-11  修改原因：本地采集报告的材料必须读取配置
  // unit.material，避免历史记录和 Excel 导出把单位名称错误地当成材料。
  parsed.material = _localReportMaterialName(deviceCode, unitCode);
  parsed.deviceGroupId =
      '${parsed.connectionId}_${parsed.mtypeCode}_${parsed.dtypeCode}';
  unawaited(GetIt.I<ConfigStorageProvider>().recordObservedDevice(
    deviceCode: parsed.mtypeCode,
    deviceName: parsed.deviceName,
    unitCode: parsed.dtypeCode,
    unitName: parsed.unitName,
    source: 'monitorBoardLocal',
  ));
  return parsed;
}

ParsedData _serverPacketRowToParsed(
  Map<String, dynamic> row,
  String deviceName,
  String deviceId,
) {
  final value = _safeDouble(row['Value'] ?? row['ShowValue']) ?? 0;
  final deviceCode = _safeInt(row['DeviceCode']);
  final unitCode = _safeInt(row['UnitCode']);
  final shown = row['ShowValue']?.toString() ?? '$value';
  final parsed = ParsedData(
    deviceId: deviceId,
    connectionId: 'server_$deviceId',
    mtypeCode: deviceCode,
    dtypeCode: unitCode,
    dValue: value,
    strValue: shown,
    nDecimalPlaces: _safeInt(row['DecimalPlaces']),
    timestamp: DateTime.tryParse(
          row['TimeIso']?.toString() ?? row['Time']?.toString() ?? '',
        ) ??
        DateTime.now(),
  );
  parsed.deviceName = _localReportDeviceConfigName(deviceCode, deviceName);
  parsed.showName = deviceName;
  parsed.unitName = _localReportUnitName(deviceCode, unitCode);
  parsed.material = _localReportMaterialName(deviceCode, unitCode);
  parsed.deviceGroupId =
      '${parsed.connectionId}_${parsed.mtypeCode}_${parsed.dtypeCode}';
  return parsed;
}

String _localReportDeviceConfigName(int deviceCode, String fallback) {
  try {
    final name =
        GetIt.I<DownloadConfigProvider>().getDeviceName(deviceCode, fallback);
    if (name.trim().isNotEmpty && name.trim() != fallback) {
      return name.trim();
    }
  } catch (_) {}

  for (final observed
      in GetIt.I<ConfigStorageProvider>().observedDeviceConfigs) {
    if (observed.deviceCode != deviceCode) continue;
    final name = observed.deviceName.trim();
    if (name.isNotEmpty) return name;
  }
  return fallback;
}

Future<String> _localReportDeviceName(
  String configId,
  String fallback, {
  String? reportId,
}) async {
  if (reportId == null || reportId.isEmpty) return fallback;
  try {
    final rows = await GetIt.I<AppDatabase>().getMonitorBoardLocalRelayPackets(
      configId,
      reportId: reportId,
      limit: 1,
    );
    if (rows.isEmpty) return fallback;
    final deviceCode = _safeInt(rows.first['deviceCode']);
    if (deviceCode <= 0) return fallback;
    return _localReportDeviceConfigName(deviceCode, fallback);
  } catch (_) {
    return fallback;
  }
}

String _localReportUnitName(int deviceCode, int unitCode) {
  final fallback = unitCode == 0 ? '' : 'U$unitCode';
  try {
    return GetIt.I<DownloadConfigProvider>()
        .getUniteName(deviceCode, unitCode, fallback)
        .trim();
  } catch (_) {
    return fallback;
  }
}

String _localReportMaterialName(int deviceCode, int unitCode) {
  try {
    return GetIt.I<DownloadConfigProvider>()
        .getMaterialName(deviceCode, unitCode, '')
        .trim();
  } catch (_) {
    return '';
  }
}

MonitorBoardStats? _statsForData(List<ParsedData> data) {
  if (data.isEmpty) return null;
  final values = data.map((item) => item.dValue).toList();
  return MonitorBoardStats(
    min: values.reduce((a, b) => a < b ? a : b),
    max: values.reduce((a, b) => a > b ? a : b),
    avg: values.reduce((a, b) => a + b) / values.length,
    count: values.length,
    decimalPlaces: data.last.nDecimalPlaces,
  );
}

String _serverReportDeviceName(
  Map<String, dynamic> report,
  Map<String, dynamic> device,
  String fallback,
) {
  final configName = device['Name']?.toString().trim() ?? '';
  for (final source in [report, device]) {
    for (final key in const ['DeviceName', '_DisplayName']) {
      final value = source[key]?.toString().trim() ?? '';
      if (value.isNotEmpty && value != 'null' && value != configName) {
        return value;
      }
    }
  }

  final deviceCode = _safeInt(report['DeviceCode'] ?? device['DeviceCode']);
  final defaultName = report['DeviceName']?.toString().trim().isNotEmpty == true
      ? report['DeviceName'].toString()
      : device['DeviceName']?.toString().trim().isNotEmpty == true
          ? device['DeviceName'].toString()
          : (configName.isNotEmpty ? configName : fallback);
  if (deviceCode > 0) {
    try {
      final name = GetIt.I<DownloadConfigProvider>()
          .getDeviceName(deviceCode, defaultName);
      if (name.trim().isNotEmpty) return name.trim();
    } catch (_) {}
  }
  return defaultName.trim().isNotEmpty ? defaultName.trim() : fallback;
}

String _formatTime(DateTime? time) {
  if (time == null) return '-';
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

int _safeInt(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? 0;
}

double? _safeDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}
