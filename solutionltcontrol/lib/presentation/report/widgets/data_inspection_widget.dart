import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_point_entity.dart';
import 'package:open_filex/open_filex.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../../services/database/app_database.dart';
import '../../../../services/export/word_export_service.dart';
import 'base_data_query_widget.dart';
import 'data_inspection_detail_page.dart';

class DataInspectionWidget
    extends BaseDataQueryWidget<DataInspectionRecordEntity> {
  const DataInspectionWidget({super.key});

  @override
  State<DataInspectionWidget> createState() => _DataInspectionWidgetState();
}

class _DataInspectionWidgetState extends BaseDataQueryState<
    DataInspectionRecordEntity, DataInspectionWidget> {
  // 使用 GetIt 获取单例
  AppDatabase get _database => GetIt.I<AppDatabase>();
  final Set<String> _loadingRecordIds = {};
  final Set<String> _loadedRecordIds = {};
  final Map<String, String> _loadErrors = {};
  final Set<String> _expandedRecordIds = {};

  // 缓存已加载的点数据，避免查询覆盖
  final Map<String, List<DataInspectionPointEntity>> _pointsCache = {};

  @override
  Future<int> getRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    return await _database.getDataInspectionRecordsCount(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
    );
  }

  @override
  Future<List<DataInspectionRecordEntity>> queryRecordsPaginated({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) async {
    final results = await _database.queryDataInspectionRecordsBasic(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      page: page,
      pageSize: pageSize,
    );

    final list = results.toList();
    // 恢复缓存的点数据
    for (var r in list) {
      if (_pointsCache.containsKey(r.uid)) {
        r.points = List.from(_pointsCache[r.uid]!);
        _loadedRecordIds.add(r.uid);
      }
    }
    return list;
  }

  @override
  Future<void> deleteRecords(List<String> uids) async {
    final userCode = context.read<UserProvider>().userCode;
    await _database.deleteDataInspectionRecords(uids, userCode: userCode);
    // 清理缓存
    for (var uid in uids) {
      _pointsCache.remove(uid);
      _loadedRecordIds.remove(uid);
    }
  }

  @override
  Future<void> deletePacket(String packetUid) async {
    final userCode = context.read<UserProvider>().userCode;
    await _database
        .deleteDataInspectionPackets([packetUid], userCode: userCode);
  }

  @override
  String getItemUid(DataInspectionRecordEntity item) => item.uid;

  @override
  String getExcelFileName() => 'data_inspection';

  @override
  String getExcelSheetName() {
    final lang = context.read<DownloadLanguageProvider>();
    return lang.translate('data_inspection.sheet_name');
  }

  @override
  String getRecordTypeText() {
    final lang = context.read<DownloadLanguageProvider>();
    return lang.translate('data_inspection.record_type');
  }

  @override
  List<CellValue> getExcelHeaders() {
    final lang = context.read<DownloadLanguageProvider>();
    return [
      TextCellValue(lang.translate('data_inspection.header.name')),
      TextCellValue(lang.translate('data_inspection.header.time')),
      TextCellValue(lang.translate('data_inspection.header.person')),
      TextCellValue(lang.translate('data_inspection.header.address')),
      TextCellValue(lang.translate('data_inspection.header.remark')),
      TextCellValue(lang.translate('data_inspection.header.point')),
      TextCellValue(lang.translate('data_inspection.header.device')),
      TextCellValue(lang.translate('data_inspection.header.point_remark')),
      TextCellValue(lang.translate('data_inspection.header.measure_item')),
      TextCellValue(lang.translate('data_inspection.header.unit')),
      TextCellValue(lang.translate('data_inspection.header.value')),
      TextCellValue(lang.translate('data_inspection.header.measure_time')),
    ];
  }

  @override
  List<List<CellValue>> getExcelRowsForItem(DataInspectionRecordEntity item,
      DownloadConfigProvider downloadConfigProvider) {
    final rows = <List<CellValue>>[];

    if (item.points != null && item.points!.isNotEmpty) {
      for (var point in item.points!) {
        if (point.packets != null && point.packets!.isNotEmpty) {
          for (var packet in point.packets!) {
            rows.add([
              TextCellValue(item.inspectionName ?? ''),
              TextCellValue(
                item.inspectionTime?.toString().substring(0, 19) ?? '',
              ),
              TextCellValue(item.inspectionPerson ?? ''),
              TextCellValue(item.location ?? ''),
              TextCellValue(item.inspectionMark ?? ''),
              TextCellValue(point.pointName ?? ''),
              TextCellValue(downloadConfigProvider.getDeviceName(
                  point.mtCode, point.mtName)),
              TextCellValue(point.pointMark ?? ''),
              TextCellValue(downloadConfigProvider.getDeviceName(
                  point.mtCode, point.mtName)),
              TextCellValue(downloadConfigProvider.getUniteName(
                  point.mtCode, point.uniteCode, point.uniteName)),
              TextCellValue(packet.value?.toString() ?? ''),
              TextCellValue(
                packet.createDateTime?.toString().substring(0, 19) ?? '',
              ),
            ]);
          }
        } else {
          rows.add([
            TextCellValue(item.inspectionName ?? ''),
            TextCellValue(
              item.inspectionTime?.toString().substring(0, 19) ?? '',
            ),
            TextCellValue(item.inspectionPerson ?? ''),
            TextCellValue(item.location ?? ''),
            TextCellValue(item.inspectionMark ?? ''),
            TextCellValue(point.pointName ?? ''),
            TextCellValue(downloadConfigProvider.getDeviceName(
                point.mtCode, point.mtName)),
            TextCellValue(point.pointMark ?? ''),
            TextCellValue(''),
            TextCellValue(''),
            TextCellValue(''),
            TextCellValue(''),
          ]);
        }
      }
    } else {
      rows.add([
        TextCellValue(item.inspectionName ?? ''),
        TextCellValue(item.inspectionTime?.toString().substring(0, 19) ?? ''),
        TextCellValue(item.inspectionPerson ?? ''),
        TextCellValue(item.location ?? ''),
        TextCellValue(item.inspectionMark ?? ''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ]);
    }

    return rows;
  }

  Future<void> _loadPointsForRecord(
    DataInspectionRecordEntity item, {
    bool force = false,
  }) async {
    if (_loadingRecordIds.contains(item.uid)) return;

    if (!force) {
      final hasPoints = item.points != null && item.points!.isNotEmpty;
      if (_loadedRecordIds.contains(item.uid) && hasPoints) {
        return;
      }
    }

    setState(() {
      _loadingRecordIds.add(item.uid);
      _loadErrors.remove(item.uid);
    });

    try {
      final points = await _database.getDataInspectionPointsById(item.uid);
      if (!mounted) return;
      setState(() {
        item.points = points;
        _pointsCache[item.uid] = List.from(points); // 写缓存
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
  Future<void> exportToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<DataInspectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();
    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载数据点
    for (var item in exportList) {
      if (item.points == null) {
        try {
          item.points = await _database.getDataInspectionPointsById(item.uid);
        } catch (_) {}
      }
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

  @override
  Future<void> saveToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<DataInspectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();
    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载数据点
    for (var item in exportList) {
      if (item.points == null) {
        try {
          item.points = await _database.getDataInspectionPointsById(item.uid);
        } catch (_) {}
      }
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
          Log.w('Failed to get export dialog title: $e');
        }

        String? outputFile = await FilePicker.platform.saveFile(
          dialogTitle: dialogTitle,
          fileName:
              '${getExcelFileName()}_${DateTime.now().millisecondsSinceEpoch}.xlsx',
          type: FileType.custom,
          allowedExtensions: ['xlsx'],
          bytes: data,
        );

        if (outputFile == null) {
          // User canceled
          return;
        }

        if (!Platform.isAndroid && !Platform.isIOS) {
          // FilePicker saveFile might return a path without extension on some platforms, ensure it has it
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

  /// 导出到Word文档
  Future<void> exportToWord(DownloadConfigProvider downloadConfigProvider,
      {List<DataInspectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();

    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载数据点
    for (var item in exportList) {
      if (item.points == null) {
        try {
          item.points = await _database.getDataInspectionPointsById(item.uid);
        } catch (_) {}
      }
    }

    try {
      // 显示导出中提示
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.translate('report.exporting_word')),
            duration: const Duration(seconds: 2),
          ),
        );
      }

      final File file;
      if (exportList.length == 1) {
        // 单个记录
        file = await WordExportService.exportInspectionToWord(
          exportList[0],
          downloadConfigProvider,
          lang,
        );
      } else {
        // 多个记录
        file = await WordExportService.exportMultipleInspectionsToWord(
          exportList,
          downloadConfigProvider,
          lang,
        );
      }

      // 使用系统分享功能分享到微信等应用
      if (!mounted) return;
      await ShareUtils.shareXFiles(
        context,
        [XFile(file.path)],
        subject: getRecordTypeText(),
        text: lang
            .translate('report.export_count_message')
            .replaceFirst('{count}', '${exportList.length}'),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(lang.translate('report.export_word_success'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('report.export_word_failed')}: $e',
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  /// 保存到Word文档（选择保存位置）
  Future<void> saveToWord(DownloadConfigProvider downloadConfigProvider,
      {List<DataInspectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();

    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载数据点
    for (var item in exportList) {
      if (item.points == null) {
        try {
          item.points = await _database.getDataInspectionPointsById(item.uid);
        } catch (_) {}
      }
    }

    try {
      // 生成临时Word文件
      final File tempFile;
      if (exportList.length == 1) {
        tempFile = await WordExportService.exportInspectionToWord(
          exportList[0],
          downloadConfigProvider,
          lang,
        );
      } else {
        tempFile = await WordExportService.exportMultipleInspectionsToWord(
          exportList,
          downloadConfigProvider,
          lang,
        );
      }

      Uint8List fileBytes = await tempFile.readAsBytes();

      // 获取对话框标题，使用默认值作为备选
      String dialogTitle = 'Export to Word';
      try {
        dialogTitle = lang.translate('report.export_word');
      } catch (e) {
        Log.w('Failed to get export word dialog title: $e');
      }

      // 修改时间：2026-03-16  修改原因：改用真正的 .docx 格式，更新默认文件名后缀
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: exportList.length == 1
            ? '${exportList[0].inspectionName ?? 'inspection'}_${DateTime.now().millisecondsSinceEpoch}.docx'
            : 'inspections_${DateTime.now().millisecondsSinceEpoch}.docx',
        type: FileType.custom,
        allowedExtensions: ['docx'],
        bytes: fileBytes,
      );

      if (outputFile == null) {
        // User canceled, cleanup temp file
        try {
          await tempFile.delete();
        } catch (_) {}
        return;
      }

      if (!Platform.isAndroid && !Platform.isIOS) {
        // 修改时间：2026-03-16  修改原因：兜底后缀改为 .docx
        if (!outputFile.toLowerCase().endsWith('.docx')) {
          outputFile = '$outputFile.docx';
        }
        // 复制到用户选择的位置
        await tempFile.copy(outputFile);
      }

      // 删除临时文件
      try {
        await tempFile.delete();
      } catch (_) {}

      if (mounted) {
        String successMsg = 'Export to Word successful';
        String openFileLabel = 'Open File';
        try {
          successMsg = lang.translate('report.export_word_success');
          openFileLabel = lang.translate('report.open_file');
        } catch (e) {
          Log.w('Failed to get export word success messages: $e');
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMsg),
            action: SnackBarAction(
              label: openFileLabel,
              onPressed: () {
                OpenFilex.open(outputFile!);
              },
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        String failMsg = 'Export to Word failed: $e';
        try {
          failMsg = '${lang.translate('report.export_word_failed')}: $e';
        } catch (langError) {
          Log.w('Failed to get export word failed message: $langError');
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failMsg),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  @override
  void navigateToDetailPage(DownloadConfigProvider downloadConfigProvider,
      DataInspectionRecordEntity item) async {
    // 先加载点数据
    await _loadPointsForRecord(item);

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DataInspectionDetailPage(
          record: item,
          onDelete: () async {
            await deleteSingleRecord(item);
            if (context.mounted) {
              Navigator.pop(context);
            }
          },
          onExport: () => saveToWord(downloadConfigProvider, items: [item]),
          onShare: () => exportToWord(downloadConfigProvider, items: [item]),
          onPacketDelete: (packetUid) async {
            try {
              await deletePacket(packetUid);

              // 直接在当前 item 上更新
              if (mounted) {
                setState(() {
                  // 找到并删除对应的 packet
                  for (var point
                      in item.points ?? <DataInspectionPointEntity>[]) {
                    point.packets?.removeWhere((p) => p.uid == packetUid);
                  }
                  // 更新缓存
                  if (item.points != null) {
                    _pointsCache[item.uid] = List.from(item.points!);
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
                    duration: const Duration(seconds: 1),
                  ),
                );
              }
              return true;
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '${context.read<DownloadLanguageProvider>().translate('report.delete_failed_prefix')}: $e',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
              return false;
            }
          },
        ),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget buildListItem(
    BuildContext context,
    DataInspectionRecordEntity item,
    bool isSelected,
  ) {
    final lang = context.watch<DownloadLanguageProvider>();
    final downloadConfigProvider = context.watch<DownloadConfigProvider>();
    final isLoading = _loadingRecordIds.contains(item.uid);
    final loadError = _loadErrors[item.uid];
    final isExpanded = _expandedRecordIds.contains(item.uid);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: isSelected ? 4 : 1,
      child: ExpansionTile(
        key: ValueKey(item.uid),
        initiallyExpanded: isExpanded,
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
                item.inspectionName ??
                    lang.translate('data_inspection.unnamed_inspection'),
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
                    exportToWord(downloadConfigProvider, items: [item]);
                    break;
                  case 'export':
                    saveToWord(downloadConfigProvider, items: [item]);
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
                /*
                PopupMenuItem(
                  value: 'export',
                  child: Row(
                    children: [
                      const Icon(Icons.download, size: 18),
                      const SizedBox(width: 8),
                      Text(lang.translate('report.export')),
                    ],
                  ),
                ),
                */
                /*
                PopupMenuItem(
                  value: 'export_word',
                  child: Row(
                    children: [
                      const Icon(Icons.article, size: 18),
                      const SizedBox(width: 8),
                      Text(lang.translate('report.export_word')),
                    ],
                  ),
                ),
                */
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
                  const Icon(Icons.person, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    item.inspectionPerson ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.access_time, size: 14),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      item.inspectionTime?.toString().substring(0, 19) ?? '',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              if (item.location != null && item.location!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 14),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          item.location!,
                          style: const TextStyle(fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              if (item.inspectionMark != null &&
                  item.inspectionMark!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Row(
                    children: [
                      const Icon(Icons.note, size: 14),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          item.inspectionMark!,
                          style: const TextStyle(fontSize: 12),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        onExpansionChanged: (expanded) async {
          setState(() {
            if (expanded) {
              _expandedRecordIds.add(item.uid);
            } else {
              _expandedRecordIds.remove(item.uid);
            }
          });

          if (expanded) {
            await _loadPointsForRecord(item);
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
                    onPressed: () => _loadPointsForRecord(item, force: true),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(lang.translate('report.retry')),
                  ),
                ],
              ),
            )
          else if (item.points != null && item.points!.isNotEmpty)
            ...item.points!.map(
              (point) => ExpansionTile(
                leading: const Icon(Icons.location_on, size: 20),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            point.pointName ??
                                lang.translate('data_inspection.unnamed_point'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                Theme.of(context).primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${point.packets?.length ?? 0}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      downloadConfigProvider.getDeviceName(
                        point.mtCode,
                        point.mtName,
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                subtitle: point.pointMark != null && point.pointMark!.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          point.pointMark!,
                          style: const TextStyle(fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    : null,
                children: point.packets != null && point.packets!.isNotEmpty
                    ? point.packets!
                        .map(
                          (packet) => ListTile(
                            dense: true,
                            leading: const Icon(Icons.data_usage, size: 18),
                            title: Row(
                              children: [
                                Text(
                                  '${packet.value ?? ''}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  downloadConfigProvider.getUniteName(
                                    point.mtCode,
                                    point.uniteCode,
                                    point.uniteName,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Text(
                              packet.createDateTime
                                      ?.toString()
                                      .substring(0, 19) ??
                                  '',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: IconButton(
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
                                      lang.translate('report.confirm_delete'),
                                    ),
                                    content: Text(
                                      lang.translate(
                                        'data_collection.confirm_delete_packet',
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(dialogCtx).pop(false),
                                        child: Text(
                                            lang.translate('common.cancel')),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(dialogCtx).pop(true),
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.red,
                                        ),
                                        child: Text(
                                            lang.translate('common.confirm')),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirmed == true) {
                                  try {
                                    await deletePacket(packet.uid);
                                    if (context.mounted) {
                                      setState(() {
                                        point.packets?.removeWhere(
                                            (p) => p.uid == packet.uid);
                                        // 更新缓存
                                        if (item.points != null) {
                                          _pointsCache[item.uid] =
                                              List.from(item.points!);
                                        }
                                      });
                                      ScaffoldMessenger.of(context)
                                          .clearSnackBars();
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            lang.translate(
                                                'report.delete_success'),
                                          ),
                                          duration: const Duration(seconds: 1),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .clearSnackBars();
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            '${lang.translate('report.delete_failed_prefix')}: $e',
                                          ),
                                          duration: const Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  }
                                }
                              },
                            ),
                          ),
                        )
                        .toList()
                    : [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              lang.translate(
                                'data_collection.no_measurement_data',
                              ),
                              style: TextStyle(color: Colors.grey[600]),
                            ),
                          ),
                        ),
                      ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  lang.translate('data_inspection.no_points'),
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
// ...existing code...
