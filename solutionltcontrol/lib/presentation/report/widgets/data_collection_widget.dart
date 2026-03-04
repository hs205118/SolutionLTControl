import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import '../../../../data/entity/data_collection_record_entity.dart';
import '../../../../services/database/app_database.dart';
import 'base_data_query_widget.dart';
import 'data_collection_detail_page.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';

class DataCollectionWidget
    extends BaseDataQueryWidget<DataCollectionRecordEntity> {
  const DataCollectionWidget({super.key});

  @override
  State<DataCollectionWidget> createState() => _DataCollectionWidgetState();
}

class _DataCollectionWidgetState extends BaseDataQueryState<
    DataCollectionRecordEntity, DataCollectionWidget> {
  // 使用 GetIt 获取单例，而不是每次创建新实例
  AppDatabase get _database => GetIt.I<AppDatabase>();
  // 记录展开时的加载与错误状态
  final Set<String> _loadingRecordIds = {};
  final Set<String> _loadedRecordIds = {};
  final Map<String, String> _loadErrors = {};

  @override
  Future<int> getRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    return await _database.getDataCollectionRecordsCount(
        userCode: userCode, startTime: startTime, endTime: endTime);
  }

  @override
  Future<List<DataCollectionRecordEntity>> queryRecordsPaginated({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) async {
    // 仅查询记录基本信息（不带 packets）
    final results = await _database.queryDataCollectionRecordsBasic(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      page: page,
      pageSize: pageSize,
    );

    return results.toList();
  }

  @override
  Future<void> deleteRecords(List<String> uids) async {
    final userCode = context.read<UserProvider>().userCode;
    await _database.deleteDataCollectionRecords(uids, userCode: userCode);
  }

  @override
  Future<void> deletePacket(String packetUid) async {
    final userCode = context.read<UserProvider>().userCode;
    await _database
        .deleteDataCollectionPackets([packetUid], userCode: userCode);
  }

  @override
  String getItemUid(DataCollectionRecordEntity item) => item.uid;

  @override
  String getExcelFileName() => 'data_collection';

  @override
  String getExcelSheetName() {
    final lang = context.read<DownloadLanguageProvider>();
    return lang.translate('data_collection.sheet_name');
  }

  @override
  String getRecordTypeText() {
    final lang = context.read<DownloadLanguageProvider>();
    return lang.translate('data_collection.record_type');
  }

  @override
  List<CellValue> getExcelHeaders() {
    final lang = context.read<DownloadLanguageProvider>();
    return [
      TextCellValue(lang.translate('data_collection.header.index')),
      TextCellValue(lang.translate('data_collection.header.device_name')),
      TextCellValue(lang.translate('data_collection.header.created_at')),
      TextCellValue(lang.translate('data_collection.header.value')),
      TextCellValue(lang.translate('data_collection.header.material_name')),
      TextCellValue(lang.translate('data_collection.header.unit')),
    ];
  }

  String _getMaterialName(
      DownloadConfigProvider provider, int? mtCode, int? uniteCode) {
    try {
      if (mtCode == null || uniteCode == null) return '';
      var device = provider.currentSettingsConfigData.deviceList
          .firstWhere((element) => element.deviceCode == mtCode);
      var unit = device.listUnit.firstWhere((u) => u.unitCode == uniteCode);
      return unit.material;
    } catch (e) {
      return '';
    }
  }

  @override
  List<List<CellValue>> getExcelRowsForItem(DataCollectionRecordEntity item,
      DownloadConfigProvider downloadConfigProvider) {
    // Note: This method is kept for compatibility but the main export logic
    // uses manual row generation to handle packet-level grouping.
    final rows = <List<CellValue>>[];

    if (item.packets != null && item.packets!.isNotEmpty) {
      for (var packet in item.packets!) {
        rows.add([
          const IntCellValue(0), // Placeholder for index
          TextCellValue(
              downloadConfigProvider.getDeviceName(item.mtCode, item.mtName)),
          TextCellValue(item.createDateTime?.toString().substring(0, 19) ?? ''),
          TextCellValue(packet.value?.toString() ?? ''),
          TextCellValue(_getMaterialName(
              downloadConfigProvider, item.mtCode, packet.uniteCode)),
          TextCellValue(downloadConfigProvider.getUniteName(
              item.mtCode, packet.uniteCode, packet.uniteName)),
        ]);
      }
    } else {
      rows.add([
        const IntCellValue(0), // Placeholder
        TextCellValue(
            downloadConfigProvider.getDeviceName(item.mtCode, item.mtName)),
        TextCellValue(item.createDateTime?.toString().substring(0, 19) ?? ''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ]);
    }

    return rows;
  }

  @override
  Future<void> exportToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<DataCollectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();
    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载子数据
    for (var item in exportList) {
      if (item.packets == null) {
        try {
          item.packets = await _database.getDataCollectionPacketsById(item.uid);
        } catch (_) {}
      }
    }

    try {
      var excel = Excel.createExcel();

      // Group by uniteCode at PACKET level
      // Map<uniteCode, List<{record, packet}>>
      final Map<String, List<Map<String, dynamic>>> groupedData = {};

      for (var item in exportList) {
        if (item.packets != null && item.packets!.isNotEmpty) {
          for (var packet in item.packets!) {
            final key = "${packet.uniteCode}";
            groupedData
                .putIfAbsent(key, () => [])
                .add({'record': item, 'packet': packet});
          }
        }
      }

      int sheetIndex = 1;

      for (var entry in groupedData.entries) {
        final groupItems = entry.value;
        if (groupItems.isEmpty) continue;

        // Get info from first item in group
        final firstPacket =
            groupItems.first['packet'] as DataCollectionPacketEntity;

        // Find a record creation time for the sheet name (using the first record in the group)
        final firstRecord =
            groupItems.first['record'] as DataCollectionRecordEntity;
        final date = firstRecord.createDateTime ?? DateTime.now();
        final dateStr =
            "${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}";

        // Sheet Name: (SheetIndex) + "_" + UnitCode + "_" + yyyyMMdd
        final sheetName = "${sheetIndex}_${firstPacket.uniteCode}_$dateStr";

        Sheet sheetObject = excel[sheetName];

        // Headers
        sheetObject.appendRow(getExcelHeaders());

        // Rows
        int rowIndex = 1;
        for (var pair in groupItems) {
          final item = pair['record'] as DataCollectionRecordEntity;
          final packet = pair['packet'] as DataCollectionPacketEntity;

          final row = [
            IntCellValue(rowIndex++),
            TextCellValue(
                downloadConfigProvider.getDeviceName(item.mtCode, item.mtName)),
            TextCellValue(
                item.createDateTime?.toString().substring(0, 19) ?? ''),
            TextCellValue(packet.value?.toString() ?? ''),
            TextCellValue(_getMaterialName(
                downloadConfigProvider, item.mtCode, packet.uniteCode)),
            TextCellValue(downloadConfigProvider.getUniteName(
                item.mtCode, packet.uniteCode, packet.uniteName)),
          ];

          sheetObject.appendRow(row);
        }
        sheetIndex++;
      }

      // Delete default sheet if exists and we have other sheets
      if (excel.sheets.length > 1 && excel.sheets.containsKey('Sheet1')) {
        excel.delete('Sheet1');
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

  @override
  Future<void> saveToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<DataCollectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();
    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载子数据
    for (var item in exportList) {
      if (item.packets == null) {
        try {
          item.packets = await _database.getDataCollectionPacketsById(item.uid);
        } catch (_) {}
      }
    }

    try {
      var excel = Excel.createExcel();

      // Group by uniteCode at PACKET level
      final Map<String, List<Map<String, dynamic>>> groupedData = {};

      for (var item in exportList) {
        if (item.packets != null && item.packets!.isNotEmpty) {
          for (var packet in item.packets!) {
            final key = "${packet.uniteCode}";
            groupedData
                .putIfAbsent(key, () => [])
                .add({'record': item, 'packet': packet});
          }
        }
      }

      int sheetIndex = 1;

      for (var entry in groupedData.entries) {
        final groupItems = entry.value;
        if (groupItems.isEmpty) continue;

        final firstPacket =
            groupItems.first['packet'] as DataCollectionPacketEntity;

        final firstRecord =
            groupItems.first['record'] as DataCollectionRecordEntity;
        final date = firstRecord.createDateTime ?? DateTime.now();
        final dateStr =
            "${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}";

        // Sheet Name: (SheetIndex) + "_" + UnitCode + "_" + yyyyMMdd
        final sheetName = "${sheetIndex}_${firstPacket.uniteCode}_$dateStr";

        Sheet sheetObject = excel[sheetName];

        // Headers
        sheetObject.appendRow(getExcelHeaders());

        // Rows
        int rowIndex = 1;
        for (var pair in groupItems) {
          final item = pair['record'] as DataCollectionRecordEntity;
          final packet = pair['packet'] as DataCollectionPacketEntity;

          final row = [
            IntCellValue(rowIndex++),
            TextCellValue(
                downloadConfigProvider.getDeviceName(item.mtCode, item.mtName)),
            TextCellValue(
                item.createDateTime?.toString().substring(0, 19) ?? ''),
            TextCellValue(packet.value?.toString() ?? ''),
            TextCellValue(_getMaterialName(
                downloadConfigProvider, item.mtCode, packet.uniteCode)),
            TextCellValue(downloadConfigProvider.getUniteName(
                item.mtCode, packet.uniteCode, packet.uniteName)),
          ];

          sheetObject.appendRow(row);
        }
        sheetIndex++;
      }

      // Delete default sheet if exists and we have other sheets
      if (excel.sheets.length > 1 && excel.sheets.containsKey('Sheet1')) {
        excel.delete('Sheet1');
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

        try {
          // iOS 不支持选择目录 (getDirectoryPath)，因此使用 Share Sheet
          if (Platform.isIOS) {
             final directory = await getTemporaryDirectory();
             final timestamp = DateTime.now().millisecondsSinceEpoch;
             final filePath = '${directory.path}/${getExcelFileName()}_$timestamp.xlsx';
             
             File(filePath)
               ..createSync(recursive: true)
               ..writeAsBytesSync(data);
               
             if (!mounted) return;
             await ShareUtils.shareXFiles(
               context,
               [XFile(filePath)],
               subject: getRecordTypeText(),
               text: lang.translate('report.export_count_message').replaceFirst('{count}', '${exportList.length}'),
             );

             if (mounted) {
               ScaffoldMessenger.of(context).showSnackBar(
                 SnackBar(content: Text(lang.translate('report.export_success'))),
               );
             }
          } else {
             // Android, HarmonyOS, Desktop: 让用户选择存储目录
             String? outputDirectory = await FilePicker.platform.getDirectoryPath(
               dialogTitle: dialogTitle,
             );

             if (outputDirectory != null) {
                final String fileName = '${getExcelFileName()}.xlsx';
                String filePath = '$outputDirectory/$fileName';

                // 简单的路径分隔符处理
                if (Platform.isWindows) {
                   filePath = '$outputDirectory\\$fileName';
                }

                File(filePath)
                  ..createSync(recursive: true)
                  ..writeAsBytesSync(data);

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(lang.translate('report.export_success'))),
                  );
                }
             }
          }
        } catch (e) {
            Log.e('Export failed: $e');
            if (mounted) {
               ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${lang.translate('report.export_failed_prefix')}: $e')),
              );
            }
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

  Future<void> _loadPacketsForRecord(DataCollectionRecordEntity item) async {
    // 如果已经在加载中则直接返回
    if (_loadingRecordIds.contains(item.uid)) return;

    // 非强制刷新时：只有当未标记为已加载或 item.packets 为空/未加载时才去加载
    final hasPackets = item.packets != null && item.packets!.isNotEmpty;
    if (_loadedRecordIds.contains(item.uid) && hasPackets) {
      return;
    }

    setState(() {
      _loadingRecordIds.add(item.uid);
      _loadErrors.remove(item.uid);
    });

    try {
      final packets = await _database.getDataCollectionPacketsById(item.uid);
      if (!mounted) return;
      setState(() {
        item.packets = packets;
        _loadedRecordIds.add(item.uid);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadErrors[item.uid] = '$e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingRecordIds.remove(item.uid);
        });
      }
    }
  }

  @override
  void navigateToDetailPage(DownloadConfigProvider downloadConfigProvider,
      DataCollectionRecordEntity item) async {
    // 先确保已加载 packets
    await _loadPacketsForRecord(item);

    if (!mounted) return;

    // 跳转到详情页
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DataCollectionDetailPage(
          record: item,
          onDelete: () async {
            await deleteSingleRecord(item);
            if (context.mounted) {
              Navigator.pop(context);
            }
          },
          onExport: () => saveToExcel(downloadConfigProvider, items: [item]),
          onShare: () => exportToExcel(downloadConfigProvider, items: [item]),
          onPacketDelete: (packetUid) async {
            try {
              // 删除数据库记录
              await deletePacket(packetUid);

              // 直接在当前 item 上更新 UI
              if (mounted) {
                setState(() {
                  // 移除对应的 packet
                  item.packets?.removeWhere((p) => p.uid == packetUid);

                  // 同步 subDataCount
                  if (item.subDataCount > 0) {
                    item.subDataCount = item.subDataCount - 1;
                  }

                  // 同步已加载标记
                  if (item.packets == null || item.packets!.isEmpty) {
                    _loadedRecordIds.remove(item.uid);
                  } else {
                    _loadedRecordIds.add(item.uid);
                  }
                });
              }

              if (context.mounted) {
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(
                        context
                            .read<DownloadLanguageProvider>()
                            .translate('report.delete_success'),
                      ),
                      duration: const Duration(seconds: 1)),
                );
              }
              return true;
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(
                          '${context.read<DownloadLanguageProvider>().translate('report.delete_failed_prefix')}: $e'),
                      duration: const Duration(seconds: 2)),
                );
              }
              return false;
            }
          },
        ),
      ),
    );

    // 返回后刷新当前页面以确保数据一致（如果 item 仍在列表中）
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget buildListItem(
    BuildContext context,
    DataCollectionRecordEntity item,
    bool isSelected,
  ) {
    final lang = context.watch<DownloadLanguageProvider>();
    final downloadConfigProvider = context.read<DownloadConfigProvider>();
    final isLoading = _loadingRecordIds.contains(item.uid);
    final loadError = _loadErrors[item.uid];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: isSelected ? 4 : 1,
      child: ExpansionTile(
        leading: Checkbox(
          value: isSelected,
          onChanged: (bool? value) {
            setState(() {
              if (value == true) {
                selectedItems.add(item.uid);
              } else {
                selectedItems.remove(item.uid);
              }
              onSelectionChanged();
            });
          },
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                downloadConfigProvider.getDeviceName(item.mtCode, item.mtName),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (value) {
                switch (value) {
                  case 'view':
                    navigateToDetailPage(downloadConfigProvider, item);
                    break;
                  case 'share':
                    exportToExcel(downloadConfigProvider, items: [item]);
                    break;
                  case 'export':
                    saveToExcel(downloadConfigProvider, items: [item]);
                    break;
                  case 'delete':
                    deleteSingleRecord(item);
                    break;
                }
              },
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
                //PopupMenuItem(
                //  value: 'export',
                //  child: Row(
                //    children: [
                //      const Icon(Icons.download, size: 18),
                //      const SizedBox(width: 8),
                //      Text(lang.translate('report.export')),
                //    ],
                //  ),
                //),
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
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.access_time, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    item.createDateTime?.toString().substring(0, 19) ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.category, size: 14),
                  const SizedBox(width: 4),
                  const SizedBox(width: 16),
                  Chip(
                    label: Text(
                      lang
                          .translate('data_collection.sub_data_count_with_unit')
                          .replaceFirst('{count}', '${item.subDataCount}'),
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
        onExpansionChanged: (expanded) async {
          if (expanded) {
            // 展开时按需加载该记录的明细
            await _loadPacketsForRecord(item);
          } else if (selectedItems.isNotEmpty) {
            setState(() {
              isQueryPanelExpanded = true;
            });
          }
        },
        children: [
          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (loadError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Row(
                children: [
                  const Icon(Icons.error, color: Colors.red, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      loadError,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _loadPacketsForRecord(item),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(lang.translate('report.retry')),
                  ),
                ],
              ),
            )
          else
            ...((item.packets ?? const [])
                .map(
                  (packet) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.data_usage, size: 20),
                    title: Row(
                      children: [
                        Text('${packet.value ?? ''}'),
                        const SizedBox(width: 8),
                        Text(
                          downloadConfigProvider.getUniteName(
                              item.mtCode, packet.uniteCode, packet.uniteName),
                          style:
                              TextStyle(fontSize: 12, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      _getMaterialName(downloadConfigProvider, item.mtCode,
                          packet.uniteCode),
                      style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          packet.createDateTime?.toString().substring(11, 19) ??
                              '',
                          style: const TextStyle(fontSize: 11),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                            size: 20,
                          ),
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (dialogCtx) => AlertDialog(
                                title: Text(
                                    lang.translate('report.confirm_delete')),
                                content: Text(lang.translate(
                                    'data_collection.confirm_delete_packet')),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogCtx).pop(false),
                                    child:
                                        Text(lang.translate('common.cancel')),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogCtx).pop(true),
                                    style: TextButton.styleFrom(
                                        foregroundColor: Colors.red),
                                    child:
                                        Text(lang.translate('common.confirm')),
                                  ),
                                ],
                              ),
                            );

                            if (confirmed != true) return;

                            final packetUid =
                                packet.uid; // capture before await
                            try {
                              await deletePacket(packetUid);

                              if (mounted) {
                                setState(() {
                                  // 从当前 item 移除对应 packet，保持 ExpansionTile 展开状态
                                  item.packets
                                      ?.removeWhere((p) => p.uid == packetUid);

                                  // 同步 subDataCount（若存在）
                                  try {
                                    if (item.subDataCount > 0) {
                                      item.subDataCount = item.subDataCount - 1;
                                    }
                                  } catch (_) {}

                                  // 同步已加载标记
                                  if (item.packets == null ||
                                      item.packets!.isEmpty) {
                                    _loadedRecordIds.remove(item.uid);
                                  } else {
                                    _loadedRecordIds.add(item.uid);
                                  }
                                });

                                ScaffoldMessenger.of(context).clearSnackBars();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(lang
                                          .translate('report.delete_success')),
                                      duration: const Duration(seconds: 1)),
                                );
                              }
                            } catch (e) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).clearSnackBars();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      '${lang.translate('report.delete_failed_prefix')}: $e'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                )
                .toList()),
        ],
      ),
    );
  }
}
