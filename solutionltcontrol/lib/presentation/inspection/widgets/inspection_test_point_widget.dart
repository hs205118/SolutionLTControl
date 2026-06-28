import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

import '../../../data/datasources/communication/i_comm_manager.dart';
import '../../scan/widgets/scan_bluetooth_widget.dart';
import '../inspection_view_model.dart';
import 'inspection_base_widget.dart';
import 'inspection_test_point_select_dialog.dart';

class InspectionTestPointWidget extends InspectionBaseWidget {
  const InspectionTestPointWidget({super.key});

  @override
  State<InspectionTestPointWidget> createState() =>
      _InspectionTestPointWidgetState();
}

class _InspectionTestPointWidgetState
    extends InspectionBaseWidgetState<InspectionTestPointWidget> {
  String? selectedDevice = "";

  String? _selectedInspectionConnectionId(InspectionViewModel viewModel) {
    final rsp = viewModel.currentProcessor.runningSectionProvider;
    final candidates = <String?>[
      selectedDevice,
      viewModel.selectedDevice,
      rsp.getInspectionConnectionId(),
    ];

    for (final candidate in candidates) {
      if (candidate == null || candidate.isEmpty) continue;
      final manager = viewModel.multi.getManagerByConnectionId(candidate);
      if (manager != null &&
          manager.usage == CommManagerUsage.inspection &&
          manager.status != CommStatus.disconnectedAfterConnected) {
        selectedDevice = candidate;
        return candidate;
      }
    }

    selectedDevice = '';
    return null;
  }

  ICommManager? _selectedManager(InspectionViewModel viewModel) {
    final current = _selectedInspectionConnectionId(viewModel);
    if (current != null && current.isNotEmpty) {
      final manager = viewModel.multi.getManagerByConnectionId(current);
      if (manager != null &&
          manager.usage == CommManagerUsage.inspection &&
          manager.status != CommStatus.disconnectedAfterConnected) {
        return manager;
      }
    }
    return null;
  }

  bool _hasCollectingPoint(InspectionViewModel viewModel) {
    return viewModel.currentInspection?.testPoints.any((p) => p.isCollecting) ==
        true;
  }

  ICommManager? _activeInspectionConnection(InspectionViewModel viewModel) {
    final selectedManager = _selectedManager(viewModel);
    if (selectedManager != null &&
        selectedManager.status != CommStatus.disconnectedAfterConnected) {
      return selectedManager;
    }
    try {
      return viewModel.multi.getManagerNotDisconnect().firstWhere(
            (manager) => manager.usage == CommManagerUsage.inspection,
          );
    } catch (_) {
      return null;
    }
  }

  bool _ensureInspectionDeviceDisconnected(
    InspectionViewModel viewModel,
    DownloadLanguageProvider lang,
  ) {
    final manager = _activeInspectionConnection(viewModel);
    if (manager == null) return true;
    _showSnack(
      lang
          .translate('inspection.tp.disconnect_before_finish')
          .replaceAll('{name}', manager.getShowName()),
    );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<InspectionViewModel>();
    final lang = context.read<DownloadLanguageProvider>();
    final selectedManager = _selectedManager(viewModel);
    final connected = selectedManager?.status == CommStatus.connected;

    return Column(
      children: [
        // 标题
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          alignment: Alignment.centerLeft,
          child: Text(
            lang.translate('inspection.tp.title'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        // 设备选择和按钮区域
        Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              _buildInspectionDeviceBar(
                viewModel,
                lang,
                selectedManager,
                connected,
              ),
              const SizedBox(height: 12),
              // 第二行：操作按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        _addTestPoint(viewModel, lang);
                      },
                      icon: const Icon(Icons.add, size: 16),
                      label: Text(
                        lang.translate('inspection.tp.add_point'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        await _importTestPoint(viewModel, lang);
                      },
                      icon: const Icon(Icons.file_download, size: 16),
                      label: Text(
                        lang.translate('inspection.tp.import_point'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        _completeInspection(viewModel);
                      },
                      icon: const Icon(Icons.check, size: 16),
                      label: Text(
                        lang.translate('inspection.tp.complete_inspection'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        _cancelInspection(viewModel);
                      },
                      icon: const Icon(Icons.cancel, size: 16),
                      label: Text(
                        lang.translate('common.cancel'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // 测试点列表
        Expanded(
          child: viewModel.currentInspection?.testPoints.isEmpty ?? true
              ? _buildEmptyState()
              : ListView.builder(
                  itemCount:
                      viewModel.currentInspection?.testPoints.length ?? 0,
                  itemBuilder: (context, index) {
                    return _buildTestPointCard(viewModel, index);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildInspectionDeviceBar(
    InspectionViewModel viewModel,
    DownloadLanguageProvider lang,
    ICommManager? manager,
    bool connected,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusText = manager == null
        ? lang.translate('mb.local.not_connected')
        : '${manager.getShowName()} · ${_inspectionCommStatusText(manager.status, lang)}';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(
            connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
            color: connected ? Colors.green : colorScheme.outline,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                if (manager == null)
                  FilledButton.icon(
                    onPressed: () =>
                        _openInspectionConnectPage(viewModel, lang),
                    icon: const Icon(Icons.bluetooth_searching, size: 18),
                    label: Text(lang.translate('mb.local.connect_device')),
                  )
                else if (connected)
                  OutlinedButton.icon(
                    onPressed: () =>
                        _disconnectInspectionDevice(viewModel, manager),
                    icon:
                        const Icon(Icons.link_off, size: 18, color: Colors.red),
                    label: Text(
                      lang.translate('mb.local.disconnect'),
                      style: const TextStyle(color: Colors.red),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            _disconnectInspectionDevice(viewModel, manager),
                        icon: const Icon(
                          Icons.link_off,
                          size: 18,
                          color: Colors.red,
                        ),
                        label: Text(
                          lang.translate('mb.local.disconnect'),
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _restartInspectionDevice(viewModel, manager),
                        icon: const Icon(Icons.link, size: 18),
                        label: Text(lang.translate('mb.local.reconnect')),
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

  Future<void> _openInspectionConnectPage(
    InspectionViewModel viewModel,
    DownloadLanguageProvider lang,
  ) async {
    final beforeIds = viewModel.multi
        .getManagerNotDisconnect()
        .map((manager) => manager.connectionId)
        .toSet();
    final connectedManager = await Navigator.push<ICommManager>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _InspectionConnectPage(multi: viewModel.multi),
      ),
    );
    if (!mounted) return;
    final manager = connectedManager ??
        viewModel.multi
            .getManagerNotDisconnect()
            .cast<ICommManager?>()
            .firstWhere(
              (manager) =>
                  manager != null &&
                  manager.usage == CommManagerUsage.inspection &&
                  !beforeIds.contains(manager.connectionId),
              orElse: () => null,
            );
    if (manager == null) return;
    if (manager.usage != CommManagerUsage.inspection) {
      _showSnack(lang.translate('inspection.tp.select_inspection_device'));
      return;
    }
    setState(() {
      selectedDevice = manager.connectionId;
      viewModel.setSelectedDevice(selectedDevice);
      viewModel.currentProcessor.runningSectionProvider
          .setInspectionConnectionId(selectedDevice);
    });
    _showSnack(
      lang.translate('inspection.tp.connected_device').replaceAll(
            '{name}',
            manager.getShowName(),
          ),
    );
  }

  Future<void> _disconnectInspectionDevice(
    InspectionViewModel viewModel,
    ICommManager manager,
  ) async {
    final lang = context.read<DownloadLanguageProvider>();
    if (_hasCollectingPoint(viewModel) ||
        manager.recvStatus == CommDataRecvStatus.recving) {
      _showSnack(lang.translate('inspection.tp.stop_before_disconnect'));
      return;
    }
    try {
      await viewModel.multi.disconnectManager(manager);
      if (!mounted) return;
      setState(() {
        selectedDevice = '';
        viewModel.setSelectedDevice('');
        viewModel.currentProcessor.runningSectionProvider
            .setInspectionConnectionId('');
      });
    } catch (e) {
      _showSnack('${lang.translate('scan.disconnect_failed_prefix')}$e');
    }
  }

  Future<void> _restartInspectionDevice(
    InspectionViewModel viewModel,
    ICommManager manager,
  ) async {
    final lang = context.read<DownloadLanguageProvider>();
    try {
      final ok = await viewModel.multi.restartManager(manager);
      if (!mounted) return;
      if (ok) {
        setState(() {
          selectedDevice = manager.connectionId;
          viewModel.setSelectedDevice(selectedDevice);
          viewModel.currentProcessor.runningSectionProvider
              .setInspectionConnectionId(selectedDevice);
        });
      } else {
        _showSnack(lang.translate('scan.reconnect_failed'));
      }
    } catch (e) {
      _showSnack('${lang.translate('scan.reconnect_failed')}$e');
    }
  }

  void _showSnack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _inspectionCommStatusText(
    CommStatus status,
    DownloadLanguageProvider lang,
  ) {
    switch (status) {
      case CommStatus.connected:
        return lang.translate('status.connected');
      case CommStatus.disconnectByRemote:
        return lang.translate('status.disconnected_by_remote');
      case CommStatus.disconnectedAfterConnected:
        return lang.translate('status.disconnected');
    }
  }

  // 空状态提示
  Widget _buildEmptyState() {
    final lang = context.read<DownloadLanguageProvider>();
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.playlist_add, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            lang.translate('inspection.tp.empty.title'),
            style: TextStyle(fontSize: 16, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Text(
            lang.translate('inspection.tp.empty.hint'),
            style: TextStyle(fontSize: 14, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  // 测试点卡片

  // 测试点卡片
  Widget _buildTestPointCard(InspectionViewModel viewModel, int index) {
    final point = viewModel.currentInspection!.testPoints[index];
    final isCurrentlyCollecting =
        viewModel.currentCollectingPointIndex == index;
    final lang = context.read<DownloadLanguageProvider>();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      child: Column(
        children: [
          // 测试点头部 - 优化布局
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 第一行：名称 + 采集状态徽章
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        point.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isCurrentlyCollecting)
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.white.withValues(alpha: 0.5),
                                    blurRadius: 4,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              lang.translate('inspection.tp.collecting_badge'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // 第二行：数据条数 + 操作按钮
                Row(
                  children: [
                    // 数据条数
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.blue.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.bar_chart,
                            size: 16,
                            color: Colors.blue,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${point.data.length}',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.blue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    // 开始/停止采集按钮
                    ElevatedButton.icon(
                      onPressed:
                          _selectedInspectionConnectionId(viewModel) != null
                              ? () => _toggleDataCollection(viewModel, index)
                              : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            point.isCollecting ? Colors.red : Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(
                        point.isCollecting ? Icons.stop : Icons.play_arrow,
                        size: 16,
                      ),
                      label: Text(
                        point.isCollecting
                            ? lang.translate('inspection.tp.stop_collect')
                            : lang.translate('inspection.tp.start_collect'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 删除按钮
                    OutlinedButton.icon(
                      onPressed: () =>
                          _confirmDeleteTestPoint(viewModel, index),
                      icon:
                          const Icon(Icons.delete, size: 16, color: Colors.red),
                      label: Text(
                        lang.translate('report.delete'),
                        style: const TextStyle(fontSize: 12, color: Colors.red),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        side: const BorderSide(color: Colors.red),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 展开/收起按钮
                    IconButton(
                      icon: Icon(
                        point.isExpanded
                            ? Icons.expand_less
                            : Icons.expand_more,
                      ),
                      onPressed: () {
                        setState(() {
                          point.isExpanded = !point.isExpanded;
                        });
                      },
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 数据表格（可折叠）
          if (point.isExpanded && point.data.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Table(
                border: TableBorder.all(color: Colors.grey),
                children: [
                  // 表头
                  TableRow(
                    decoration: BoxDecoration(color: Colors.grey[200]),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          lang.translate('inspection.tp.table.time'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          lang.translate('inspection.tp.table.value'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          lang.translate('inspection.tp.table.action'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  // 数据行
                  ...point.data.map(
                    (data) => TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            DateFormat('HH:mm:ss').format(data.receiveTime),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(data.value.toStringAsFixed(2)),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: IconButton(
                            icon: const Icon(
                              Icons.delete,
                              size: 18,
                              color: Colors.red,
                            ),
                            onPressed: () =>
                                _deleteTestData(viewModel, index, data.id),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (point.isExpanded && point.data.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                lang.translate('inspection.tp.no_data'),
                style: TextStyle(color: Colors.grey[600]),
              ),
            ),
        ],
      ),
    );
  }

  void _addTestPoint(
      InspectionViewModel viewModel, DownloadLanguageProvider lang) {
    debugPrint("添加测试点按钮点击");
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        // ✅ 重命名为 dialogContext 避免混淆
        String pointName = '';
        return AlertDialog(
          title: Text(lang.translate('inspection.tp.add_dialog.title')),
          content: TextField(
            onChanged: (value) => pointName = value,
            decoration: InputDecoration(
              hintText: lang.translate('inspection.tp.add_dialog.hint'),
              border: const OutlineInputBorder(),
            ),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(), // ✅ 使用 dialogContext
              child: Text(lang.translate('common.cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                // ✅ 在这里关闭对话框，使用 dialogContext
                Navigator.of(dialogContext).pop();
                // ✅ 然后调用创建方法
                _createTestPoint(viewModel, pointName);
              },
              child: Text(lang.translate('inspection.tp.add_point')),
            ),
          ],
        );
      },
    );
  }

  // 优化导入测试点功能
  Future<void> _importTestPoint(
      InspectionViewModel viewModel, DownloadLanguageProvider lang) async {
    BuildContext? loadingDialogContext;
    try {
      final result = await InspectionTreeDialog.show(
        lang: lang,
        context: context,
        fetchRecords: viewModel.getTestDataForRecordImportEntity,
        fetchPointsForRecord: viewModel.getTestDataForPointsImportEntity,
      );

      if (result == null || !mounted) return;
      // 显示导入中的加载对话框，保存对话框的 context

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          loadingDialogContext = dialogContext;
          return PopScope(
            canPop: false,
            child: Center(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(lang.translate('inspection.tp.import.loading')),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );

      // 执行导入
      bool success = false;
      try {
        success = await viewModel.importTestPoints(
          result.pointUids,
          result.pointNames,
        );
      } finally {
        // 确保加载对话框被关闭
        if (loadingDialogContext != null) {
          Navigator.of(loadingDialogContext!).pop();
          loadingDialogContext = null;
        }
      }

      // 显示结果
      if (!context.mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              lang
                  .translate('inspection.tp.import.success')
                  .replaceFirst('{count}', '${result.pointUids.length}'),
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.translate('inspection.tp.import.failed')),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint("导入测试点出错: $e");

      // 确保关闭可能打开的加载对话框
      if (mounted) {
        // 尝试关闭可能存在的加载对话框
        try {
          if (loadingDialogContext != null) {
            Navigator.of(loadingDialogContext!).pop();
            loadingDialogContext = null;
          }
        } catch (_) {
          // 忽略关闭失败的错误
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('inspection.tp.import.error_prefix')}: $e',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _createTestPoint(InspectionViewModel viewModel, String pointName) async {
    // 1. 先验证输入
    final lang = context.read<DownloadLanguageProvider>();
    if (pointName.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              lang.translate('inspection.tp.create.input_required'),
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    // 3. 再执行异步操作
    bool bSuccess = await viewModel.createTestPoint(pointName.trim());

    // 4. 检查 widget 是否还在树中
    if (!mounted) return;

    // 5. 显示结果
    if (!bSuccess) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('inspection.tp.create.failed_title')),
          content: Text(lang.translate('inspection.tp.create.failed_content')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(lang.translate('common.ok')),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.translate('inspection.tp.create.success')),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  // 开始/停止数据收集
  Future<void> _toggleDataCollection(
    InspectionViewModel viewModel,
    int pointIndex,
  ) async {
    final processor = viewModel.currentProcessor;
    final rsp = processor.runningSectionProvider;
    final lang = context.read<DownloadLanguageProvider>();
    final connectionId = _selectedInspectionConnectionId(viewModel);
    final manager = connectionId == null || connectionId.isEmpty
        ? null
        : viewModel.multi.getManagerByConnectionId(connectionId);

    if (manager == null ||
        manager.usage != CommManagerUsage.inspection ||
        manager.status == CommStatus.disconnectedAfterConnected) {
      _showSnack(lang.translate('inspection.tp.connect_device_first'));
      return;
    }

    final point = viewModel.currentInspection!.testPoints[pointIndex];

    if (point.isCollecting) {
      setState(() {
        point.isCollecting = false;
        viewModel.currentCollectingPointIndex = null;
        // 若没有其它点在采集中，则整体关闭巡检状态
        final anyCollecting = viewModel.currentInspection!.testPoints
            .any((p) => p.isCollecting == true);
        if (!anyCollecting) {
          rsp.setInspectionTestPointUId('', '');
        }
      });
      if (!_hasCollectingPoint(viewModel)) {
        await manager.pauseReceivingData();
      }
      return;
    }

    try {
      if (manager.status == CommStatus.disconnectByRemote) {
        await viewModel.multi.restartManager(manager);
      }
      if (manager.recvStatus == CommDataRecvStatus.stopped) {
        await manager.resumeReceivingData();
      } else if (manager.recvStatus != CommDataRecvStatus.recving) {
        await manager.startReceivingData();
      }
    } catch (e) {
      _showSnack('${lang.translate('scan.start_receiving_failed')}$e');
      return;
    }

    if (!mounted) return;
    setState(() {
      if (viewModel.currentCollectingPointIndex != null) {
        viewModel
            .currentInspection!
            .testPoints[viewModel.currentCollectingPointIndex!]
            .isCollecting = false;
      }

      point.isCollecting = true;
      viewModel.currentCollectingPointIndex = pointIndex;
      selectedDevice = connectionId;
      viewModel.setSelectedDevice(connectionId);
      rsp.setInspectionTestPointUId(point.uId, connectionId);
    });
  }

  // 确认删除测试点
  Future<void> _confirmDeleteTestPoint(
    InspectionViewModel viewModel,
    int index,
  ) async {
    final lang = context.read<DownloadLanguageProvider>();
    final point = viewModel.currentInspection!.testPoints[index];
    final int dataCount = point.data.length;

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(lang.translate('inspection.tp.delete_point.title')),
        content: Text(
          lang
              .translate('inspection.tp.delete_point.content')
              .replaceFirst('{name}', point.name)
              .replaceFirst('{count}', '$dataCount'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(lang.translate('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(lang.translate('report.delete')),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await _deleteTestPoint(viewModel, index);
    }
  }

  // 删除测试点及其数据
  Future<void> _deleteTestPoint(
    InspectionViewModel viewModel,
    int index,
  ) async {
    final lang = context.read<DownloadLanguageProvider>();
    final processor = viewModel.currentProcessor;
    final point = viewModel.currentInspection!.testPoints[index];

    // 如果正在采集该点，先停止
    if (viewModel.currentCollectingPointIndex == index) {
      setState(() {
        point.isCollecting = false;
        viewModel.currentCollectingPointIndex = null;
      });
    }

    // 可选：显示简单的加载提示
    BuildContext? dialogCtx;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) {
        dialogCtx = c;
        return Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Text(lang.translate('inspection.tp.deleting')),
                ],
              ),
            ),
          ),
        );
      },
    );

    bool ok = true;
    String? err;
    try {
      // 删除该测试点的所有测试数据
      ok = await processor.deleteInspectionTestPoint(point.uId);

      if (!mounted) return;
      setState(() {
        viewModel.currentInspection!.testPoints.removeAt(index);
        // 调整采集索引
        if (viewModel.currentCollectingPointIndex != null) {
          if (viewModel.currentCollectingPointIndex! > index) {
            viewModel.currentCollectingPointIndex =
                viewModel.currentCollectingPointIndex! - 1;
          } else if (viewModel.currentCollectingPointIndex == index) {
            viewModel.currentCollectingPointIndex = null;
          }
        }
      });
    } catch (e) {
      ok = false;
      err = e.toString();
    } finally {
      // 关闭加载提示
      try {
        if (dialogCtx != null) {
          Navigator.of(dialogCtx!, rootNavigator: true).pop();
        } else {
          Navigator.of(context, rootNavigator: true).pop();
        }
      } catch (_) {}
    }

    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.translate('inspection.tp.delete_point.success')),
          duration: const Duration(seconds: 1),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.translate('inspection.tp.delete_point.partial_failed_prefix')}: $err',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // 删除测试数据
  void _deleteTestData(
    InspectionViewModel viewModel,
    int pointIndex,
    String dataId,
  ) async {
    final processor = viewModel.currentProcessor;
    final lang = context.read<DownloadLanguageProvider>();
    // 确认删除
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(lang.translate('inspection.tp.delete_data.confirm_title')),
        content: Text(
          lang.translate('inspection.tp.delete_data.confirm_content'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(lang.translate('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(lang.translate('report.delete')),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      await processor.deleteTestData(dataId);

      if (!mounted) return;

      setState(() {
        viewModel.currentInspection!.testPoints[pointIndex].data.removeWhere(
          (data) => data.id == dataId,
        );
      });

      debugPrint("删除测试数据成功");

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.translate('inspection.tp.delete_data.success')),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      debugPrint("删除测试数据失败: $e");

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.translate('inspection.tp.delete_data.failed_prefix')}: $e',
          ),
        ),
      );
    }
  }

  // 从设备采集数据

  // 完成巡检（提交）- 优化验证
  void _completeInspection(InspectionViewModel viewModel) async {
    if (viewModel.currentInspection == null) return;
    final lang = context.read<DownloadLanguageProvider>();
    if (!_ensureInspectionDeviceDisconnected(viewModel, lang)) {
      return;
    }
    // 验证信息完整性
    ValidationResult validation = viewModel.validateInspectionInfo();

    if (!validation.isValid) {
      // 显示验证错误
      showDialog(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.warning, color: Colors.orange),
                const SizedBox(width: 8),
                Text(
                  lang.translate('inspection.tp.validation.incomplete_title'),
                ),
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
                        const Text(
                          '• ',
                          style: TextStyle(fontSize: 16),
                        ),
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

    // 二次确认
    bool? confirm = await showDialog<bool>(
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

    // 显示提交中
    BuildContext? submittingDialogContext;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        submittingDialogContext = dialogContext;
        return PopScope(
          canPop: false,
          child: Center(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(lang.translate('inspection.tp.submitting')),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    bool bSuccess = false;
    try {
      bSuccess = await viewModel.completeInspection();
    } finally {
      // 确保关闭加载对话框：优先用弹窗的 context 关闭，兜底用 rootNavigator
      try {
        if (submittingDialogContext != null) {
          Navigator.of(submittingDialogContext!, rootNavigator: true).pop();
          submittingDialogContext = null;
        } else {
          Navigator.of(context, rootNavigator: true).pop();
        }
      } catch (_) {}
    }

    if (!mounted) return;

    if (bSuccess) {
      showDialog(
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
            content: Text(
              lang.translate('inspection.tp.submit.success_content'),
            ),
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
          content: Text(lang.translate('inspection.tp.submit.failed')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // 取消巡检
  void _cancelInspection(InspectionViewModel viewModel) async {
    final lang = context.read<DownloadLanguageProvider>();
    if (!_ensureInspectionDeviceDisconnected(viewModel, lang)) {
      return;
    }
    // 确认取消
    bool? confirm = await showDialog<bool>(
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

    bool bSuccess = await viewModel.cancelInspection();

    if (!mounted) return;

    if (bSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.translate('inspection.tp.cancel.success')),
          backgroundColor: Colors.orange,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.translate('inspection.tp.cancel.failed')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

class _InspectionConnectPage extends StatelessWidget {
  final MultiCommManager multi;

  const _InspectionConnectPage({required this.multi});

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('inspection.tp.connect_collect_device')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(lang.translate('common.ok')),
          ),
        ],
      ),
      body: ScanBluetoothWidget(
        multi: multi,
        showConnectedDevices: true,
        managerUsage: CommManagerUsage.inspection,
        onConnected: (manager) => Navigator.pop(context, manager),
      ),
    );
  }
}
