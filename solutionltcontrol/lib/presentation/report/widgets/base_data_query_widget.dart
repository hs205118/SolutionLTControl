import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/entity/root_sync_entity.dart';
import 'package:solutionltcontrol/services/sync/sync_service.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';

import '../../../config/download_language_provider.dart';
import '../report_sync_visibility.dart';

/// 数据查询Widget的抽象基类
abstract class BaseDataQueryWidget<T> extends StatefulWidget {
  const BaseDataQueryWidget({super.key});
}

abstract class BaseDataQueryState<T, W extends BaseDataQueryWidget<T>>
    extends State<W> {
  // 公共控制器
  final TextEditingController startTimeController = TextEditingController();
  final TextEditingController endTimeController = TextEditingController();
  final TextEditingController searchController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  // 公共状态变量
  DateTime? startTime;
  DateTime? endTime;
  List<T> dataList = [];
  Set<String> selectedItems = {};
  bool isLoading = false;
  bool isLoadingMore = false;
  bool hasMoreData = true;
  int currentPage = 0;
  final int pageSize = 20;
  int totalCount = 0;
  bool isQueryPanelExpanded = false;
  bool isUploadingUnsynced = false;
  String uploadProgressMessage = '';

  @override
  void initState() {
    super.initState();
    scrollController.addListener(_onScroll);

    queryData();
  }

  @override
  void dispose() {
    startTimeController.dispose();
    endTimeController.dispose();
    searchController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (scrollController.position.pixels >=
        scrollController.position.maxScrollExtent - 200) {
      if (!isLoadingMore && hasMoreData) {
        _loadMoreData();
      }
    }
  }

  // 抽象方法 - 子类必须实现
  Future<int> getRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  });

  Future<List<T>> queryRecordsPaginated({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  });

  Future<void> deleteRecords(List<String> uids);

  Future<void> deletePacket(String packetUid);

  String getItemUid(T item);

  String getExcelFileName();

  String getExcelSheetName();

  List<CellValue> getExcelHeaders();

  List<List<CellValue>> getExcelRowsForItem(
      T item, DownloadConfigProvider downloadConfigProvider);

  Widget buildListItem(BuildContext context, T item, bool isSelected);

  String getEmptyDataText() {
    final lang = context.read<DownloadLanguageProvider>();
    return lang.translate('report.no_data');
  }

  String getRecordTypeText();

  Widget buildReportActionMenu({
    required ValueChanged<String> onSelected,
  }) {
    final lang = context.watch<DownloadLanguageProvider>();
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 20),
      onSelected: onSelected,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'view',
          child: Row(
            children: [
              const Icon(Icons.visibility, size: 18),
              const SizedBox(width: 8),
              Text(lang.translate('common.view_detail')),
            ],
          ),
        ),
        if (allowsReportEditing)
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
          value: 'export',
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
    );
  }

  Widget buildSyncStatusIcon(Object item) {
    if (item is! RootSyncEntity) return const SizedBox.shrink();

    final lang = context.watch<DownloadLanguageProvider>();
    final isSynced = item.syncStatus == 1;
    final color = isSynced ? Colors.green : Colors.orange;
    final icon = isSynced ? Icons.cloud_done : Icons.cloud_upload_outlined;
    final tooltipKey =
        isSynced ? 'report.sync_status.synced' : 'report.sync_status.unsynced';

    return Tooltip(
      message: lang.translate(tooltipKey),
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Icon(icon, size: 18, color: color),
      ),
    );
  }

  Future<String?> showReportNameEditDialog(String initialName) async {
    final lang = context.read<DownloadLanguageProvider>();
    // 修改时间：2026-07-16  修改原因：原实现在 Navigator.pop 后立即
    // dispose controller，但对话框退场动画中的 TextField 仍在组件树上，
    // 取消巡检报告编辑时会扰乱 EditableText 的 GlobalKey 和依赖清理时序。
    // 改由弹窗 State 在自身真正 dispose 时销毁 controller，并直接返回名称。
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _ReportNameEditDialog(
        initialName: initialName,
        title: lang.translate('mb_report.edit_report'),
        label: lang.translate('mb_server.report_name'),
        cancelLabel: lang.translate('common.cancel'),
        saveLabel: lang.translate('common.save'),
      ),
    );
    final trimmedName = name?.trim();
    if (trimmedName == null || trimmedName.isEmpty) return null;
    return trimmedName;
  }

  // 导航到详情页面
  void navigateToDetailPage(
      DownloadConfigProvider downloadConfigProvider, T item);

  // 公共方法
  Future<void> selectDateTime(BuildContext context, bool isStartTime) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );

    if (!mounted) return;
    if (picked != null) {
      final selectedDateTime = DateTime(
        picked.year,
        picked.month,
        picked.day,
        isStartTime ? 0 : 23,
        isStartTime ? 0 : 59,
        isStartTime ? 0 : 59,
      );

      setState(() {
        if (isStartTime) {
          startTime = selectedDateTime;
          startTimeController.text =
              '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
        } else {
          endTime = selectedDateTime;
          endTimeController.text =
              '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
        }
      });
    }
  }

  Future<void> queryData({bool isRefresh = true}) async {
    final userCode = context.read<UserProvider>().userCode;
    // 在第一个 await 前保存查询条件。页面销毁时 TextEditingController 也会
    // 被 dispose，异步任务恢复后不应再读取它们。
    final queryStartTime = startTime;
    final queryEndTime = endTime;
    final searchText = searchController.text.trim();
    final searchKeyword = searchText.isEmpty ? null : searchText;
    final queryPage = currentPage;

    if (isRefresh) {
      setState(() {
        isLoading = true;
        currentPage = 0;
        hasMoreData = true;
      });
    } else {
      setState(() {
        isLoadingMore = true;
      });
    }

    try {
      if (isRefresh) {
        final count = await getRecordsCount(
          userCode: userCode,
          startTime: queryStartTime,
          endTime: queryEndTime,
          searchKeyword: searchKeyword,
        );
        if (!mounted) return;
        totalCount = count;
      }

      final results = await queryRecordsPaginated(
        userCode: userCode,
        startTime: queryStartTime,
        endTime: queryEndTime,
        searchKeyword: searchKeyword,
        page: queryPage,
        pageSize: pageSize,
      );

      if (!mounted) return;
      setState(() {
        if (isRefresh) {
          dataList = results;
          selectedItems.clear();
          isQueryPanelExpanded = false;
        } else {
          dataList.addAll(results);
        }

        hasMoreData = dataList.length < totalCount && results.isNotEmpty;

        if (!isRefresh) {
          currentPage++;
        }
      });
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('report.query_failed_prefix')}: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
          isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadMoreData() async {
    if (!hasMoreData || isLoadingMore) return;
    currentPage++;
    await queryData(isRefresh: false);
  }

  void resetFilters() {
    setState(() {
      startTimeController.clear();
      endTimeController.clear();
      searchController.clear();
      startTime = null;
      endTime = null;
      dataList.clear();
      selectedItems.clear();
      currentPage = 0;
      hasMoreData = true;
      totalCount = 0;
    });
    queryData();
  }

  Future<void> exportToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<T>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();
    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    try {
      var excel = Excel.createExcel();
      Sheet sheetObject = excel[getExcelSheetName()];

      sheetObject.appendRow(getExcelHeaders());

      for (var item in exportList) {
        final rows = getExcelRowsForItem(item, downloadConfigProvider);
        for (var row in rows) {
          sheetObject.appendRow(row);
        }
      }

      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final filePath =
          '${directory.path}/${getExcelFileName()}_$timestamp.xlsx';

      File(filePath)
        ..createSync(recursive: true)
        ..writeAsBytesSync(excel.encode()!);

      if (!mounted) return;
      await ShareUtils.shareXFiles(
        context,
        [XFile(filePath)],
        subject: getRecordTypeText(),
        text: lang
            .translate('report.export_count_message')
            .replaceFirst('{count}', '${exportList.length}'),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(lang.translate('report.export_success'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('report.export_failed_prefix')}: $e',
            ),
          ),
        );
      }
    }
  }

  Future<void> saveToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<T>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();
    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    try {
      var excel = Excel.createExcel();
      Sheet sheetObject = excel[getExcelSheetName()];

      sheetObject.appendRow(getExcelHeaders());

      for (var item in exportList) {
        final rows = getExcelRowsForItem(item, downloadConfigProvider);
        for (var row in rows) {
          sheetObject.appendRow(row);
        }
      }

      var fileBytes = excel.encode();
      if (fileBytes != null) {
        Uint8List data = Uint8List.fromList(fileBytes);

        // 获取对话框标题，使用默认值作为备选
        String dialogTitle = 'Export';
        try {
          dialogTitle = lang.translate('report.export');
        } catch (e) {
          // 如果翻译失败，使用默认值
          Log.w('Failed to get export dialog title: $e');
        }

        String? outputFile = await FilePicker.platform.saveFile(
          dialogTitle: dialogTitle,
          fileName: '${getExcelFileName()}.xlsx',
          type: FileType.custom,
          allowedExtensions: ['xlsx'],
          bytes: data,
        );

        if (outputFile == null) {
          // User canceled the picker
          return;
        }

        if (!Platform.isAndroid && !Platform.isIOS) {
          // Ensure extension if not present (sometimes needed on some platforms, file_picker handles it well usually)
          if (!outputFile.toLowerCase().endsWith('.xlsx')) {
            outputFile = '$outputFile.xlsx';
          }
          File(outputFile)
            ..createSync(recursive: true)
            ..writeAsBytesSync(fileBytes);
        }

        if (mounted) {
          String successMsg = 'Export successful';
          try {
            successMsg = lang.translate('report.export_success');
          } catch (e) {
            Log.w('Failed to get export success message: $e');
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(successMsg)),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        String failMsg = 'Export failed: $e';
        try {
          failMsg = '${lang.translate('report.export_failed_prefix')}: $e';
        } catch (langError) {
          Log.w('Failed to get export failed message: $langError');
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failMsg),
          ),
        );
      }
    }
  }

  Future<void> deleteSelected() async {
    final lang = context.read<DownloadLanguageProvider>();
    if (selectedItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.translate('report.please_select_data_to_delete')),
        ),
      );
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(lang.translate('report.confirm_delete')),
          content: Text(
            lang
                .translate('report.confirm_delete_selected')
                .replaceFirst('{count}', '${selectedItems.length}'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(lang.translate('common.cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: Text(lang.translate('common.confirm')),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await deleteRecords(selectedItems.toList());
        await queryData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(lang.translate('report.delete_success'))),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${lang.translate('report.delete_failed_prefix')}: $e',
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> deleteSingleRecord(T item) async {
    final lang = context.read<DownloadLanguageProvider>();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(lang.translate('report.confirm_delete')),
          content: Text(lang.translate('report.confirm_delete_single')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(lang.translate('common.cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: Text(lang.translate('common.confirm')),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await deleteRecords([getItemUid(item)]);
        await queryData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(lang.translate('report.delete_success'))),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${lang.translate('report.delete_failed_prefix')}: $e',
              ),
            ),
          );
        }
      }
    }
  }

  bool get supportsServerSync => true;

  /// 服务器缓存页面只读取、导出和整份删除，不向服务器提交改名等修改。
  bool get allowsReportEditing => true;

  Future<void> uploadUnsyncedReports() async {
    if (isUploadingUnsynced) return;

    final lang = context.read<DownloadLanguageProvider>();
    final userProvider = context.read<UserProvider>();
    final userConfigProvider = context.read<UserConfigProvider>();
    final syncService = context.read<SyncService>();
    if (!userProvider.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('sync.login_required'))),
      );
      return;
    }
    if (!await userConfigProvider.getSyncData()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('sync.enable_required'))),
      );
      return;
    }
    setState(() {
      isUploadingUnsynced = true;
      uploadProgressMessage = lang.translate('report.sync.uploading_unsynced');
    });

    try {
      final result = await syncService
          .syncUploadToServer(
        showProgress: true,
        includeInspectionReports: true,
        onProgress: (message) {
          if (!mounted) return;
          setState(() => uploadProgressMessage = message);
        },
      )
          .timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          Log.e('报告批量同步到服务器超时');
          return SyncResult(
            success: false,
            message: lang.translate('report.sync.upload_timeout'),
          );
        },
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.success ? Colors.green : Colors.red,
        ),
      );
      await queryData();
    } catch (e, stackTrace) {
      Log.e('报告批量同步到服务器失败', error: e, stackTrace: stackTrace);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.translate('report.sync.upload_failed_prefix')}: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isUploadingUnsynced = false;
          uploadProgressMessage = '';
        });
      }
    }
  }

  void onSelectionChanged() {
    setState(() {
      // 当有选中项时自动展开查询面板
      //如果没有选中则收起查询面板
      if (selectedItems.isNotEmpty && !isQueryPanelExpanded) {
        isQueryPanelExpanded = true;
      } else if (selectedItems.isEmpty && isQueryPanelExpanded) {
        isQueryPanelExpanded = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildQueryPanel(),
        if (dataList.isNotEmpty) _buildStatisticsBar(),
        Expanded(child: _buildDataList()),
      ],
    );
  }

  Widget _buildQueryPanel() {
    final lang = context.watch<DownloadLanguageProvider>();
    final user = context.watch<UserProvider>();
    DownloadConfigProvider downloadConfigProvider =
        context.read<DownloadConfigProvider>();
    return Card(
      margin: const EdgeInsets.all(8.0),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.filter_list),
            title: Text(lang.translate('report.query_conditions')),
            trailing: Icon(
              isQueryPanelExpanded
                  ? Icons.keyboard_arrow_up
                  : Icons.keyboard_arrow_down,
            ),
            onTap: () {
              setState(() {
                isQueryPanelExpanded = !isQueryPanelExpanded;
              });
            },
          ),
          if (isQueryPanelExpanded)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: startTimeController,
                          decoration: InputDecoration(
                            labelText: lang.translate('report.start_time'),
                            suffixIcon: const Icon(Icons.calendar_today),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          readOnly: true,
                          onTap: () => selectDateTime(context, true),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: endTimeController,
                          decoration: InputDecoration(
                            labelText: lang.translate('report.end_time'),
                            suffixIcon: const Icon(Icons.calendar_today),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          readOnly: true,
                          onTap: () => selectDateTime(context, false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: searchController,
                    decoration: InputDecoration(
                      labelText: lang.translate('report.keyword_search'),
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: isLoading ? null : () => queryData(),
                        icon: const Icon(Icons.search, size: 18),
                        label: Text(lang.translate('report.search')),
                      ),
                      OutlinedButton.icon(
                        onPressed: resetFilters,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(lang.translate('report.reset')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => exportToExcel(downloadConfigProvider),
                        icon: const Icon(Icons.download, size: 18),
                        label: Text(lang.translate('report.export')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => saveToExcel(downloadConfigProvider),
                        icon: const Icon(Icons.save_alt, size: 18),
                        label: Text(lang.translate('common.save')),
                      ),
                      OutlinedButton.icon(
                        onPressed: deleteSelected,
                        icon: const Icon(Icons.delete, size: 18),
                        label: Text(lang.translate('report.delete')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                      ),
                      // 修改时间：2026-07-11  修改原因：同步按钮仅对
                      // 已登录账号有意义，未登录时直接隐藏；已登录但
                      // 未启用同步时仍显示，点击后由 uploadUnsyncedReports
                      // 给出“请先启用数据同步”提示。
                      if (shouldShowReportSyncButton(
                        isLoggedIn: user.isLoggedIn,
                        supportsServerSync: supportsServerSync,
                      ))
                        FilledButton.icon(
                          onPressed: isUploadingUnsynced
                              ? null
                              : uploadUnsyncedReports,
                          icon: isUploadingUnsynced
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
                  if (isUploadingUnsynced &&
                      uploadProgressMessage.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        uploadProgressMessage,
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

  Widget _buildStatisticsBar() {
    final lang = context.watch<DownloadLanguageProvider>();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            lang
                .translate('report.stats_total_and_shown')
                .replaceFirst('{total}', '$totalCount')
                .replaceFirst('{shown}', '${dataList.length}'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (selectedItems.isNotEmpty)
            Chip(
              label: Text(
                lang
                    .translate('report.selected_count')
                    .replaceFirst('{count}', '${selectedItems.length}'),
              ),
              deleteIcon: const Icon(Icons.close, size: 16),
              onDeleted: () {
                setState(() {
                  selectedItems.clear();
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _buildDataList() {
    final lang = context.watch<DownloadLanguageProvider>();
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (dataList.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              getEmptyDataText(),
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.all(8),
      itemCount: dataList.length + (hasMoreData ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == dataList.length) {
          return Container(
            padding: const EdgeInsets.all(16.0),
            child: Center(
              child: isLoadingMore
                  ? const CircularProgressIndicator()
                  : Text(lang.translate('report.loaded_all_data')),
            ),
          );
        }

        final item = dataList[index];
        final isSelected = selectedItems.contains(getItemUid(item));

        return buildListItem(context, item, isSelected);
      },
    );
  }
}

class _ReportNameEditDialog extends StatefulWidget {
  final String initialName;
  final String title;
  final String label;
  final String cancelLabel;
  final String saveLabel;

  const _ReportNameEditDialog({
    required this.initialName,
    required this.title,
    required this.label,
    required this.cancelLabel,
    required this.saveLabel,
  });

  @override
  State<_ReportNameEditDialog> createState() => _ReportNameEditDialogState();
}

class _ReportNameEditDialogState extends State<_ReportNameEditDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(widget.saveLabel),
        ),
      ],
    );
  }

  void _save() {
    Navigator.of(context).pop(_controller.text);
  }
}
