import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/format_utils.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:solutionltcontrol/services/export/report_excel_export_service.dart';
import 'package:solutionltcontrol/services/export/report_export_loading.dart';
import 'package:solutionltcontrol/services/api/api_client_http.dart';
import 'package:solutionltcontrol/services/sync/server_report_cache_service.dart';
import 'base_data_query_widget.dart';
import 'raw_data_record_detail_page.dart'; // 我们将创建这个详情页

class RawDataReportWidget
    extends BaseDataQueryWidget<RawDataCollectionRecordEntity> {
  final String? uidPrefix;
  final bool serverCache;

  const RawDataReportWidget({
    super.key,
    this.uidPrefix,
    this.serverCache = false,
  });

  const RawDataReportWidget.serverCache({super.key})
      : uidPrefix = null,
        serverCache = true;

  @override
  State<RawDataReportWidget> createState() => _RawDataReportWidgetState();
}

class _RawDataReportWidgetState extends BaseDataQueryState<
    RawDataCollectionRecordEntity, RawDataReportWidget> {
  // 使用 GetIt 获取单例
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
    if (widget.serverCache) {
      return (await _queryServerRecords(
        userCode: userCode,
        startTime: startTime,
        endTime: endTime,
        searchKeyword: searchKeyword,
      ))
          .length;
    }
    return await _database.getRawDataCollectionRecordsCount(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      uidPrefix: widget.uidPrefix,
    );
  }

  @override
  Future<List<RawDataCollectionRecordEntity>> queryRecordsPaginated({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) async {
    if (widget.serverCache) {
      final records = await _queryServerRecords(
        userCode: userCode,
        startTime: startTime,
        endTime: endTime,
        searchKeyword: searchKeyword,
      );
      final start = (page * pageSize).clamp(0, records.length);
      final end = (start + pageSize).clamp(start, records.length);
      return records.sublist(start, end);
    }
    return await _database.queryRawDataCollectionRecordsBasic(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      uidPrefix: widget.uidPrefix,
      page: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<void> deleteRecords(List<String> uids) async {
    final userCode = context.read<UserProvider>().userCode;
    if (widget.serverCache) {
      if (userCode == null || userCode.isEmpty) return;
      await ApiClientHttp(context.read<UserProvider>())
          .deleteServerReportCacheItems([
        for (final uid in uids)
          {
            'Category': ServerReportCategory.liteCollection,
            'ServerId': uid,
          },
      ]);
      await _database.deleteServerReportCacheItems(
        userCode: userCode,
        category: ServerReportCategory.liteCollection,
        serverIds: uids,
      );
      return;
    }
    await _database.deleteRawDataCollectionRecords(uids, userCode: userCode);
  }

  Future<List<RawDataCollectionRecordEntity>> _queryServerRecords({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    if (userCode == null || userCode.isEmpty) return const [];
    final rows = await _database.getServerReportCache(
      userCode: userCode,
      category: ServerReportCategory.liteCollection,
    );
    final keyword = searchKeyword?.trim().toLowerCase() ?? '';
    final records = <RawDataCollectionRecordEntity>[];
    for (final row in rows) {
      final decoded = jsonDecode(row['detailJson']?.toString() ?? '{}');
      if (decoded is! Map) continue;
      final record = RawDataCollectionRecordEntity.fromMap(
        Map<String, dynamic>.from(decoded),
      )..syncStatus = 1;
      final time = record.createDateTime;
      if (startTime != null && time != null && time.isBefore(startTime)) {
        continue;
      }
      if (endTime != null && time != null && time.isAfter(endTime)) continue;
      final title = (record.showName ?? record.uid).toLowerCase();
      if (keyword.isNotEmpty && !title.contains(keyword)) continue;
      records.add(record);
    }
    return records;
  }

  @override
  bool get supportsServerSync => !widget.serverCache;

  @override
  bool get allowsReportEditing => !widget.serverCache;

  @override
  String getItemUid(RawDataCollectionRecordEntity item) => item.uid;

  @override
  String getExcelFileName() => 'raw_data_collection';

  @override
  String getExcelSheetName() {
    final lang = context.read<DownloadLanguageProvider>();
    return lang.translate('raw_data_report.sheet_name'); // 新增多语言键
  }

  @override
  String getRecordTypeText() {
    final lang = context.read<DownloadLanguageProvider>();
    return lang.translate('raw_data_report.record_type'); // 新增多语言键
  }

  @override
  List<CellValue> getExcelHeaders() {
    final lang = context.read<DownloadLanguageProvider>();
    return [
      TextCellValue(lang.translate('raw_data_report.header.device_id')),
      TextCellValue(lang.translate('raw_data_report.header.created_at')),
      TextCellValue(lang.translate('raw_data_report.header.sub_data_count')),
      TextCellValue(lang.translate('raw_data_report.header.raw_data')),
    ];
  }

  @override
  List<List<CellValue>> getExcelRowsForItem(RawDataCollectionRecordEntity item,
      DownloadConfigProvider downloadConfigProvider) {
    final rows = <List<CellValue>>[];
    // 修复：先检查 item.packets 是否为 null
    if (item.packets != null && item.packets!.isNotEmpty) {
      for (var packet in item.packets!) {
        // 使用 ! 是安全的，因为已经检查过
        rows.add([
          TextCellValue(item.uid),
          TextCellValue(item.createDateTime?.toString().substring(0, 19) ?? ''),
          TextCellValue(item.subDataCount.toString()),
          TextCellValue(FormatUtils.bytesToAsciiString(packet.rawData)),
        ]);
      }
    } else {
      rows.add([
        TextCellValue(item.uid),
        TextCellValue(item.createDateTime?.toString().substring(0, 19) ?? ''),
        TextCellValue(item.subDataCount.toString()),
        TextCellValue(''), // 保持原样，没有 packet 时数据为空
      ]);
    }
    return rows;
  }

  Future<void> _loadPacketsForRecord(RawDataCollectionRecordEntity item) async {
    if (_loadingRecordIds.contains(item.uid)) return;
    if (_loadedRecordIds.contains(item.uid) &&
        item.packets != null &&
        item.packets!.isNotEmpty) {
      return;
    }

    setState(() {
      _loadingRecordIds.add(item.uid);
      _loadErrors.remove(item.uid);
    });

    try {
      if (widget.serverCache && item.packets != null) {
        if (!mounted) return;
        setState(() => _loadedRecordIds.add(item.uid));
        return;
      }
      final packets = await _database.getRawDataCollectionPacketsById(item.uid);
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

  Future<void> _renameRecord(RawDataCollectionRecordEntity item) async {
    if (widget.serverCache) return;
    final name = await showReportNameEditDialog(item.showName ?? item.uid);
    if (name == null) return;
    await _database.updateRawDataCollectionRecordName(item.uid, name);
    await queryData();
  }

  @override
  void navigateToDetailPage(DownloadConfigProvider downloadConfigProvider,
      RawDataCollectionRecordEntity item) async {
    await _loadPacketsForRecord(item);
    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RawDataRecordDetailPage(
          record: item,
          onDelete: () async {
            await deleteSingleRecord(item);
            if (context.mounted) Navigator.pop(context);
          },
          onExport: () => saveToTxt(downloadConfigProvider, items: [item]),
          onShare: () => exportToTxt(downloadConfigProvider, items: [item]),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  /// 导出为 TXT 文件（覆盖父类的 Excel 导出）
  Future<void> exportToTxt(DownloadConfigProvider downloadConfigProvider,
      {List<RawDataCollectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();

    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载数据包
    for (var item in exportList) {
      if (item.packets == null && !widget.serverCache) {
        try {
          item.packets =
              await _database.getRawDataCollectionPacketsById(item.uid);
        } catch (_) {}
      }
    }

    try {
      // 构建 TXT 内容
      final buffer =
          _generateTxtContent(downloadConfigProvider, exportList, lang);

      // 保存文件
      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final filePath = '${directory.path}/raw_data_$timestamp.txt';

      final file = File(filePath);
      await file.writeAsString(buffer.toString(), flush: true);

      // 分享文件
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

  Future<void> saveToTxt(DownloadConfigProvider downloadConfigProvider,
      {List<RawDataCollectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    final lang = context.read<DownloadLanguageProvider>();

    if (exportList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.translate('report.no_data_to_export'))),
      );
      return;
    }

    // 确保加载数据包
    for (var item in exportList) {
      if (item.packets == null && !widget.serverCache) {
        try {
          item.packets =
              await _database.getRawDataCollectionPacketsById(item.uid);
        } catch (_) {}
      }
    }

    try {
      // 构建 TXT 内容
      final buffer =
          _generateTxtContent(downloadConfigProvider, exportList, lang);
      final fileBytes = utf8.encode(buffer.toString());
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
        fileName: 'raw_data_${DateTime.now().millisecondsSinceEpoch}.txt',
        type: FileType.custom,
        allowedExtensions: ['txt'],
        bytes: data,
      );

      if (outputFile == null) {
        return;
      }

      if (!Platform.isAndroid && !Platform.isIOS) {
        if (!outputFile.toLowerCase().endsWith('.txt')) {
          outputFile = '$outputFile.txt';
        }
        final file = File(outputFile);
        await file.writeAsBytes(data, flush: true);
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

  StringBuffer _generateTxtContent(
      DownloadConfigProvider downloadConfigProvider,
      List<RawDataCollectionRecordEntity> list,
      DownloadLanguageProvider lang) {
    final StringBuffer buffer = StringBuffer();

    for (var item in list) {
      // 添加记录头信息
      buffer.writeln('========================================');
      buffer.writeln(
          '${lang.translate('raw_data_report.header.device_id')}: ${item.showName ?? item.uid}');
      buffer.writeln(
          '${lang.translate('raw_data_report.header.created_at')}: ${item.createDateTime?.toString().substring(0, 19) ?? ''}');
      buffer.writeln(
          '${lang.translate('raw_data_report.header.sub_data_count')}: ${item.subDataCount}');
      buffer.writeln('----------------------------------------');

      // 添加原始数据
      if (item.packets != null && item.packets!.isNotEmpty) {
        for (var packet in item.packets!) {
          buffer.writeln(FormatUtils.bytesToAsciiString(packet.rawData));
        }
      }
      buffer.writeln();
    }
    return buffer;
  }

  /// 重写父类方法，使用 TXT 导出代替 Excel
  @override
  Future<void> exportToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<RawDataCollectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    if (exportList.isEmpty) return;
    for (final item in exportList) {
      if (!widget.serverCache) {
        item.packets ??=
            await _database.getRawDataCollectionPacketsById(item.uid);
      }
    }
    if (!mounted) return;
    final bytes = await runWithReportExportLoading(context,
        () => ReportExcelExportService.build(_rawExcelRows(exportList)));
    final directory = await getApplicationDocumentsDirectory();
    final path =
        '${directory.path}/raw_data_${DateTime.now().millisecondsSinceEpoch}.xlsx';
    await File(path).writeAsBytes(bytes, flush: true);
    if (!mounted) return;
    await ShareUtils.shareXFiles(context, [XFile(path)],
        subject: getRecordTypeText());
  }

  @override
  Future<void> saveToExcel(DownloadConfigProvider downloadConfigProvider,
      {List<RawDataCollectionRecordEntity>? items}) async {
    final exportList = items ?? dataList;
    if (exportList.isEmpty) return;
    for (final item in exportList) {
      if (!widget.serverCache) {
        item.packets ??=
            await _database.getRawDataCollectionPacketsById(item.uid);
      }
    }
    if (!mounted) return;
    final bytes = await runWithReportExportLoading(context,
        () => ReportExcelExportService.build(_rawExcelRows(exportList)));
    String? outputFile = await FilePicker.platform.saveFile(
      dialogTitle: 'Export',
      fileName: 'raw_data_${DateTime.now().millisecondsSinceEpoch}.xlsx',
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      bytes: bytes,
    );
    if (outputFile != null && !Platform.isAndroid && !Platform.isIOS) {
      if (!outputFile.toLowerCase().endsWith('.xlsx')) {
        outputFile = '$outputFile.xlsx';
      }
      await File(outputFile).writeAsBytes(bytes, flush: true);
    }
  }

  List<ReportExcelRow> _rawExcelRows(
      List<RawDataCollectionRecordEntity> records) {
    final rows = <ReportExcelRow>[];
    for (final record in records) {
      for (final packet in record.packets ?? const []) {
        rows.add(ReportExcelRow(
          unitCode: 0,
          device: record.showName ?? record.uid,
          generatedAt: packet.createDateTime ?? record.createDateTime,
          value: FormatUtils.bytesToAsciiString(packet.rawData),
          material: '',
          unit: '',
        ));
      }
    }
    return rows;
  }

  @override
  Widget buildListItem(BuildContext context, RawDataCollectionRecordEntity item,
      bool isSelected) {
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
                item.showName ?? item.uid,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
            buildSyncStatusIcon(item),
          ],
        ),
        trailing: buildReportActionMenu(
          onSelected: (value) {
            switch (value) {
              case 'view':
                navigateToDetailPage(downloadConfigProvider, item);
                break;
              case 'share':
                exportToTxt(downloadConfigProvider, items: [item]);
                break;
              case 'edit':
                _renameRecord(item);
                break;
              case 'export':
                saveToTxt(downloadConfigProvider, items: [item]);
                break;
              case 'delete':
                deleteSingleRecord(item);
                break;
            }
          },
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8.0),
          // 修改时间：2026-07-15  修改原因：服务端精简采集报告在窄窗口中，
          // 时间和数据包数量无法同时放入 ListTile 的单行可用宽度，改为自动换行。
          child: Wrap(
            spacing: 16,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.access_time, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    item.createDateTime?.toString().substring(0, 19) ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              if (item.subDataCount > 0)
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
        ),
        onExpansionChanged: (expanded) async {
          if (expanded) await _loadPacketsForRecord(item);
        },
        children: [
          if (isLoading)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()))
          else if (loadError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Row(children: [
                const Icon(Icons.error, color: Colors.red, size: 18),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(loadError,
                        style: const TextStyle(color: Colors.red))),
                TextButton.icon(
                    onPressed: () => _loadPacketsForRecord(item),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(lang.translate('report.retry'))),
              ]),
            )
          else
            Container(
              height: 150,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest
                  ..withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SingleChildScrollView(
                child: SizedBox(
                  width: double.infinity, // <-- 新增：强制宽度撑满父容器
                  child: SelectableText(
                    (item.packets
                            ?.map((p) =>
                                FormatUtils.bytesToAsciiString(p.rawData))
                            .join('\n')) ??
                        '',
                    style:
                        const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Future<void> deletePacket(String packetUid) {
    // TODO: implement deletePacket
    throw UnimplementedError();
  }
}
