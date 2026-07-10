import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:get_it/get_it.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../services/data/data_processor.dart';
import 'package:provider/provider.dart';

import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_point_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:solutionltcontrol/services/export/word_export_service.dart';
import 'package:solutionltcontrol/services/report/inspection_report_change_notifier.dart';
import 'package:solutionltcontrol/services/sync/sync_service.dart';
import 'package:solutionltcontrol/presentation/report/widgets/data_inspection_detail_page.dart';
import 'inspection_view_model.dart';
import 'widgets/inspection_base_infomation_widget.dart';
import 'widgets/inspection_loading_dialog.dart';
import 'widgets/inspection_test_point_widget.dart';

class InspectionPage extends StatefulWidget {
  final MultiCommManager multi;

  const InspectionPage({super.key, required this.multi});

  @override
  State<InspectionPage> createState() => _InspectionPageState();
}

class _InspectionPageState extends State<InspectionPage>
    with SingleTickerProviderStateMixin {
  static const int _reportPageSize = 8;
  late TabController _tabController;
  final ScrollController _reportScrollController = ScrollController();
  final List<DataInspectionRecordEntity> _inspectionReports = [];
  bool _reportsInitialized = false;
  bool _reportsLoading = false;
  bool _reportsLoadingMore = false;
  bool _reportRefreshScheduled = false;
  bool _wasShowingInspection = false;
  bool _hasMoreReports = true;
  Offset? _inspectionActionOffset;
  int _reportsPage = 0;
  int _reportsTotal = 0;
  static const Duration _connectionPauseTimeout = Duration(seconds: 3);
  static const Duration _finishConnectionsTimeout = Duration(seconds: 8);
  static const Duration _submitInspectionTimeout = Duration(seconds: 12);

  AppDatabase get _database => GetIt.I<AppDatabase>();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _reportScrollController.addListener(_onReportScroll);
    InspectionReportChangeNotifier.instance.addListener(
      _onInspectionReportsChanged,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_reportsInitialized) {
      _reportsInitialized = true;
      _loadInspectionReports();
    }
  }

  @override
  void dispose() {
    InspectionReportChangeNotifier.instance.removeListener(
      _onInspectionReportsChanged,
    );
    _reportScrollController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _onInspectionReportsChanged() {
    if (!mounted || _wasShowingInspection) return;
    _loadInspectionReports();
  }

  void _onReportScroll() {
    if (!_reportScrollController.hasClients) return;
    final position = _reportScrollController.position;
    if (position.pixels >= position.maxScrollExtent - 160) {
      _loadMoreInspectionReports();
    }
  }

  Future<void> _loadInspectionReports({bool refresh = true}) async {
    if (_reportsLoading || _reportsLoadingMore) return;
    if (!mounted) return;

    setState(() {
      if (refresh) {
        _reportsLoading = true;
        _reportRefreshScheduled = false;
        _reportsPage = 0;
        _hasMoreReports = true;
      } else {
        _reportsLoadingMore = true;
      }
    });

    try {
      final userCode = context.read<UserProvider>().userCode;
      if (refresh) {
        _reportsTotal = await _database.getDataInspectionRecordsCount(
          userCode: userCode,
        );
      }

      final page = refresh ? 0 : _reportsPage;
      final reports = await _database.queryDataInspectionRecordsBasic(
        userCode: userCode,
        page: page,
        pageSize: _reportPageSize,
      );

      if (!mounted) return;
      setState(() {
        if (refresh) {
          _inspectionReports
            ..clear()
            ..addAll(reports);
          _reportsPage = 1;
        } else {
          _inspectionReports.addAll(reports);
          _reportsPage++;
        }
        _hasMoreReports =
            _inspectionReports.length < _reportsTotal && reports.isNotEmpty;
      });
    } catch (e) {
      if (!mounted) return;
      final lang = context.read<DownloadLanguageProvider>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.translate('report.query_failed_prefix')}: $e',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _reportsLoading = false;
          _reportsLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadMoreInspectionReports() async {
    if (!_hasMoreReports || _reportsLoading || _reportsLoadingMore) return;
    await _loadInspectionReports(refresh: false);
  }

  void _scheduleInspectionReportsRefresh() {
    if (_reportRefreshScheduled) return;
    _reportRefreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadInspectionReports();
    });
  }

  // ...existing code...
  @override
  Widget build(BuildContext context) {
    final running = context.read<RunningSectionProvider>();

    // 3. 这里就是“提供 ChangeNotifierProvider” 的地方
    // 我们用它来包裹整个页面的UI
    return ChangeNotifierProvider(
      // `create` 回调函数负责创建 ViewModel 的实例。
      // 它只会在 Widget 第一次构建时被调用一次。
      create: (context) => InspectionViewModel(
        // 如果ViewModel需要依赖其他服务，可以从上层Provider读取
        context.read<SimpleDataProcessor>(),
        widget.multi, // 将 multi manager 传递给 ViewModel
        context.read<SyncService>(),
      ),
      // `ChangeNotifierProvider` 的 child 是页面的实际UI
      child: Scaffold(
        body: Consumer<InspectionViewModel>(
          builder: (context, vm, child) {
            // 使用 ViewModel 中的 currentInspection
            // 如果没有历史的巡检记录，则显示创建巡检按钮否则直接显示巡检页面
            if (vm.currentInspection == null) {
              if (_wasShowingInspection) {
                _wasShowingInspection = false;
                _scheduleInspectionReportsRefresh();
              }
              running.setIsInspection(false);
              return _buildInitialView(vm);
            } else {
              _wasShowingInspection = true;
              running.setIsInspection(true);
              return _buildInspectionView(vm);
            }
          },
        ),
      ),
    );
  }

  // 初始页面视图（改为接收 ViewModel）
  Widget _buildInitialView(InspectionViewModel vm) {
    final lang = context.watch<DownloadLanguageProvider>();

    if ((_reportsLoading || _reportRefreshScheduled) &&
        _inspectionReports.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_inspectionReports.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () async {
                  await _createNewInspection(vm);
                },
                icon: const Icon(Icons.add),
                label: Text(lang.translate('inspection.initial.create_button')),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadInspectionReports(),
              child: ListView.builder(
                controller: _reportScrollController,
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                itemCount: _inspectionReports.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _buildReportsHeader(lang);
                  }

                  final reportIndex = index - 1;
                  if (reportIndex >= _inspectionReports.length) {
                    return _buildReportsFooter(lang);
                  }

                  return _buildInspectionReportTile(
                    _inspectionReports[reportIndex],
                  );
                },
              ),
            ),
          ),
        ],
      );
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.assignment_add,
            size: 100,
            color: Theme.of(context).primaryColor,
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () async {
              await _createNewInspection(vm);
            },
            icon: const Icon(Icons.add),
            label: Text(lang.translate('inspection.initial.create_button')),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
              textStyle: const TextStyle(fontSize: 18),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createNewInspection(InspectionViewModel vm) async {
    // 使用 ViewModel 创建新巡检（如果 ViewModel 提供此方法）
    final lang = context.read<DownloadLanguageProvider>();
    UserProvider userProvider = context.read<UserProvider>();
    bool bSuccess = await vm.createNewInspection(userProvider);
    if (!mounted) return;
    if (!bSuccess) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('inspection.create_failed_title')),
          content: Text(lang.translate('inspection.create_failed_content')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(lang.translate('common.ok')),
            ),
          ],
        ),
      );
      return;
    }
  }

  Widget _buildReportsHeader(DownloadLanguageProvider lang) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              lang.translate('inspection.recent_reports'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          Text(
            lang
                .translate('inspection.report_count')
                .replaceFirst('{count}', '$_reportsTotal'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildReportsFooter(DownloadLanguageProvider lang) {
    if (_reportsLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_hasMoreReports) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            lang.translate('report.loaded_all_data'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }

    return const SizedBox(height: 24);
  }

  Widget _buildInspectionReportTile(DataInspectionRecordEntity item) {
    final lang = context.watch<DownloadLanguageProvider>();
    final name = item.inspectionName?.trim().isNotEmpty == true
        ? item.inspectionName!.trim()
        : lang.translate('data_inspection.unnamed_inspection');
    final timeText = _formatDateTime(item.inspectionTime);
    final inspector = item.inspectionPerson?.trim() ?? '';
    final location = item.location?.trim() ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
          child: Icon(
            Icons.assignment_turned_in,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildSyncStatusIcon(item.syncStatus == 1),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.access_time, size: 14),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      timeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (inspector.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.person, size: 14),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          inspector,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              if (location.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 14),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        onTap: () => _openInspectionReport(item),
      ),
    );
  }

  Widget _buildSyncStatusIcon(bool isSynced) {
    final lang = context.watch<DownloadLanguageProvider>();
    return Tooltip(
      message: lang.translate(
        isSynced ? 'report.sync_status.synced' : 'report.sync_status.unsynced',
      ),
      child: Icon(
        isSynced ? Icons.cloud_done : Icons.cloud_upload_outlined,
        size: 18,
        color: isSynced ? Colors.green : Colors.orange,
      ),
    );
  }

  Future<void> _openInspectionReport(DataInspectionRecordEntity item) async {
    final downloadConfigProvider = context.read<DownloadConfigProvider>();
    late DataInspectionRecordEntity detailItem;

    try {
      detailItem = await _loadInspectionRecordForReport(item);
    } catch (e) {
      if (!mounted) return;
      final lang = context.read<DownloadLanguageProvider>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.translate('report.query_failed_prefix')}: $e',
          ),
        ),
      );
      return;
    }

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DataInspectionDetailPage(
          record: detailItem,
          onDelete: () async {
            await _deleteInspectionReport(detailItem);
            if (context.mounted) {
              Navigator.pop(context);
            }
          },
          onExport: () => _shareInspectionReport(
            detailItem,
            downloadConfigProvider,
          ),
          onShare: () => _shareInspectionReport(
            detailItem,
            downloadConfigProvider,
          ),
          onPacketDelete: (packetUid) => _deleteInspectionPacket(
            detailItem,
            packetUid,
          ),
        ),
      ),
    );

    if (mounted) {
      await _loadInspectionReports();
    }
  }

  Future<DataInspectionRecordEntity> _loadInspectionRecordForReport(
    DataInspectionRecordEntity item,
  ) async {
    final records = await _database.getInspectionRecordsByUids(
      [item.uid],
      loadPoints: true,
    );
    if (records.isNotEmpty) {
      return records.first;
    }
    item.points = await _database.getDataInspectionPointsById(item.uid);
    return item;
  }

  Future<void> _deleteInspectionReport(DataInspectionRecordEntity item) async {
    final userCode = context.read<UserProvider>().userCode;
    await _database.deleteDataInspectionRecords([item.uid], userCode: userCode);
    if (!mounted) return;
    final lang = context.read<DownloadLanguageProvider>();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(lang.translate('report.delete_success'))),
    );
  }

  Future<bool> _deleteInspectionPacket(
    DataInspectionRecordEntity item,
    String packetUid,
  ) async {
    try {
      final userCode = context.read<UserProvider>().userCode;
      await _database
          .deleteDataInspectionPackets([packetUid], userCode: userCode);
      for (final point in item.points ?? <DataInspectionPointEntity>[]) {
        point.packets?.removeWhere((packet) => packet.uid == packetUid);
      }
      return true;
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('report.delete_failed_prefix')}: $e',
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _shareInspectionReport(
    DataInspectionRecordEntity item,
    DownloadConfigProvider downloadConfigProvider,
  ) async {
    final lang = context.read<DownloadLanguageProvider>();
    try {
      final exportItem = await _loadInspectionRecordForReport(item);
      final file = await WordExportService.exportInspectionToWord(
        exportItem,
        downloadConfigProvider,
        lang,
      );
      if (!mounted) return;
      await ShareUtils.shareXFiles(
        context,
        [XFile(file.path)],
        subject: lang.translate('data_inspection.record_type'),
        text: lang
            .translate('report.export_count_message')
            .replaceFirst('{count}', '1'),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.translate('report.export_word_failed')}: $e',
          ),
        ),
      );
    }
  }

  String _formatDateTime(DateTime? value) {
    if (value == null) return '';
    return value.toString().substring(0, 19);
  }

  Future<void> _completeInspection(InspectionViewModel vm) async {
    if (vm.currentInspection == null) return;
    final lang = context.read<DownloadLanguageProvider>();

    final validation = vm.validateInspectionInfo();
    if (!validation.isValid) {
      showDialog(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.warning, color: Colors.orange),
                const SizedBox(width: 8),
                Text(lang
                    .translate('inspection.tp.validation.incomplete_title')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lang.translate('inspection.tp.validation.incomplete_tip'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                ...validation.errors.map(
                  (error) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('• ', style: TextStyle(fontSize: 16)),
                        Expanded(child: Text(error)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(lang.translate('inspection.tp.validation.know')),
              ),
            ],
          );
        },
      );
      return;
    }

    final disconnectRequired =
        await _showDisconnectBluetoothRequiredDialogIfNeeded(vm);
    if (!mounted || disconnectRequired) {
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (confirmDialogContext) {
        return AlertDialog(
          title: Text(lang.translate('inspection.tp.submit.confirm_title')),
          content: Text(lang.translate('inspection.tp.submit.confirm_content')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(confirmDialogContext).pop(false),
              child: Text(lang.translate('common.cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(confirmDialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              child: Text(lang.translate('inspection.tp.submit.confirm_ok')),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;

    final loading = await showInspectionLoadingDialog(
      context: context,
      message: lang.translate('inspection.tp.submitting'),
    );

    bool success = false;
    bool submitTimedOut = false;
    try {
      await _markInspectionConnectionsFinished(vm)
          .timeout(_finishConnectionsTimeout);
      success = await vm.completeInspection().timeout(
        _submitInspectionTimeout,
        onTimeout: () {
          submitTimedOut = true;
          Log.e('提交巡检记录超时');
          return false;
        },
      );
    } catch (e, stackTrace) {
      submitTimedOut = e is TimeoutException;
      Log.e('提交巡检记录失败', error: e, stackTrace: stackTrace);
      success = false;
    } finally {
      await loading?.close();
    }

    if (!mounted) return;

    if (success) {
      await showDialog(
        context: context,
        builder: (successDialogContext) {
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 8),
                Text(lang.translate('inspection.tp.submit.success_title')),
              ],
            ),
            content:
                Text(lang.translate('inspection.tp.submit.success_content')),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.of(successDialogContext).pop(),
                child: Text(lang.translate('common.ok')),
              ),
            ],
          );
        },
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lang.translate(
              submitTimedOut
                  ? 'inspection.tp.submit.timeout'
                  : 'inspection.tp.submit.failed',
            ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _cancelInspection(InspectionViewModel vm) async {
    final lang = context.read<DownloadLanguageProvider>();

    final disconnectRequired =
        await _showDisconnectBluetoothRequiredDialogIfNeeded(vm);
    if (!mounted || disconnectRequired) {
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(lang.translate('inspection.tp.cancel_confirm.title')),
        content: Text(lang.translate('inspection.tp.cancel_confirm.content')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(lang.translate('inspection.tp.cancel_confirm.keep')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(lang.translate('inspection.tp.cancel_confirm.ok')),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      await _markInspectionConnectionsFinished(vm)
          .timeout(_finishConnectionsTimeout);
    } catch (e, stackTrace) {
      Log.e('取消巡检前停止巡检连接失败', error: e, stackTrace: stackTrace);
    }
    final success = await vm.cancelInspection();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          lang.translate(
            success
                ? 'inspection.tp.cancel.success'
                : 'inspection.tp.cancel.failed',
          ),
        ),
        backgroundColor: success ? Colors.orange : Colors.red,
      ),
    );
  }

  Future<bool> _showDisconnectBluetoothRequiredDialogIfNeeded(
    InspectionViewModel vm,
  ) async {
    final managers = await _getConnectedInspectionBluetoothManagers(vm);
    if (managers.isEmpty || !mounted) return false;

    final lang = context.read<DownloadLanguageProvider>();
    final deviceNames = managers
        .map((manager) => manager.getShowName().trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .join('\n');

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.bluetooth_disabled, color: Colors.orange),
            const SizedBox(width: 8),
            Text(lang.translate('inspection.tp.disconnect_ble.title')),
          ],
        ),
        content: Text(
          deviceNames.isEmpty
              ? lang.translate('inspection.tp.disconnect_ble.content')
              : '${lang.translate('inspection.tp.disconnect_ble.content')}\n\n$deviceNames',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(lang.translate('common.ok')),
          ),
        ],
      ),
    );
    return true;
  }

  Future<List<ICommManager>> _getConnectedInspectionBluetoothManagers(
    InspectionViewModel vm,
  ) async {
    final managers = vm.getInspectionSupportDevice().where(
          (manager) =>
              manager.usage == CommManagerUsage.inspection &&
              manager.getDeviceType() == DeviceType.bluetoothClient &&
              manager.status == CommStatus.connected,
        );

    final connectedManagers = <ICommManager>[];
    for (final manager in managers) {
      try {
        if (await manager.isConnected()) {
          connectedManagers.add(manager);
        }
      } catch (e, stackTrace) {
        Log.e(
          '检查巡检蓝牙连接状态失败: ${manager.getShowName()}(${manager.connectionId})',
          error: e,
          stackTrace: stackTrace,
        );
        connectedManagers.add(manager);
      }
    }
    return connectedManagers;
  }

  Future<void> _markInspectionConnectionsFinished(
    InspectionViewModel vm,
  ) async {
    final managers = vm.getInspectionSupportDevice();
    for (final manager in managers) {
      try {
        if (manager.recvStatus == CommDataRecvStatus.recving ||
            manager.recvStatus == CommDataRecvStatus.stopped) {
          await manager.pauseReceivingData().timeout(
            _connectionPauseTimeout,
            onTimeout: () {
              Log.e(
                '暂停巡检连接超时: ${manager.getShowName()}(${manager.connectionId})',
              );
              return false;
            },
          );
        }
        manager.recvStatus = CommDataRecvStatus.waitStart;
      } catch (e, stackTrace) {
        Log.e(
          '停止巡检连接失败: ${manager.getShowName()}(${manager.connectionId})',
          error: e,
          stackTrace: stackTrace,
        );
      }
    }
  }

  // 巡检页面视图（改为接收 ViewModel，方便在内部使用 vm）
  Widget _buildInspectionView(InspectionViewModel vm) {
    final lang = context.watch<DownloadLanguageProvider>();
    return DefaultTabController(
      length: 2,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              Column(
                children: [
                  TabBar(
                    tabs: [
                      Tab(text: lang.translate('inspection.tab.base_info')),
                      Tab(text: lang.translate('inspection.tab.test_points')),
                    ],
                  ),
                  const Expanded(
                    child: TabBarView(
                      children: [
                        InspectionBaseInfomationWidget(),
                        InspectionTestPointWidget(),
                      ],
                    ),
                  ),
                ],
              ),
              _buildInspectionFloatingActions(vm, lang, constraints.biggest),
            ],
          );
        },
      ),
    );
  }

  Widget _buildInspectionFloatingActions(
    InspectionViewModel vm,
    DownloadLanguageProvider lang,
    Size size,
  ) {
    const actionWidth = 236.0;
    const actionHeight = 48.0;
    const margin = 12.0;
    final defaultOffset = Offset(
      (size.width - actionWidth - margin).clamp(margin, double.infinity),
      (size.height - actionHeight - margin).clamp(margin, double.infinity),
    );
    final current = _inspectionActionOffset ?? defaultOffset;
    final clamped = Offset(
      current.dx
          .clamp(margin, math.max(margin, size.width - actionWidth - margin)),
      current.dy
          .clamp(margin, math.max(margin, size.height - actionHeight - margin)),
    );

    return Positioned(
      left: clamped.dx,
      top: clamped.dy,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            final next = clamped + details.delta;
            _inspectionActionOffset = Offset(
              next.dx.clamp(
                margin,
                math.max(margin, size.width - actionWidth - margin),
              ),
              next.dy.clamp(
                margin,
                math.max(margin, size.height - actionHeight - margin),
              ),
            );
          });
        },
        child: Material(
          elevation: 8,
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: actionWidth,
            height: actionHeight,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outline
                    .withValues(alpha: 0.18),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _completeInspection(vm),
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(
                      lang.translate('inspection.tp.complete_inspection'),
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 78,
                  child: FilledButton.tonalIcon(
                    onPressed: () => _cancelInspection(vm),
                    icon: const Icon(Icons.close, size: 18),
                    label: Text(
                      lang.translate('common.cancel'),
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ...existing code...
}
