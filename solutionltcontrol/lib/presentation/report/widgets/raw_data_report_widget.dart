import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/format_utils.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'base_data_query_widget.dart';
import 'raw_data_record_detail_page.dart'; // 我们将创建这个详情页

class RawDataReportWidget
    extends BaseDataQueryWidget<RawDataCollectionRecordEntity> {
  const RawDataReportWidget({super.key});

  @override
  State<RawDataReportWidget> createState() => _RawDataReportWidgetState();
}

class _RawDataReportWidgetState extends BaseDataQueryState<
    RawDataCollectionRecordEntity, RawDataReportWidget> {
  final AppDatabase _database = AppDatabase();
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
    return await _database.getRawDataCollectionRecordsCount(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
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
    return await _database.queryRawDataCollectionRecordsBasic(
      userCode: userCode,
      startTime: startTime,
      endTime: endTime,
      page: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<void> deleteRecords(List<String> uids) async {
    final userCode = context.read<UserProvider>().userCode;
    await _database.deleteRawDataCollectionRecords(uids, userCode: userCode);
  }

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
        item.packets!.isNotEmpty) return;

    setState(() {
      _loadingRecordIds.add(item.uid);
      _loadErrors.remove(item.uid);
    });

    try {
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
      if (!mounted) return;
      setState(() {
        _loadingRecordIds.remove(item.uid);
      });
    }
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
          onExport: () => exportToExcel(downloadConfigProvider, items: [item]),
        ),
      ),
    );
    if (mounted) setState(() {});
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
        title: Text(
          item.showName ?? item.uid, // 新增多语言键
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Row(
            children: [
              const Icon(Icons.access_time, size: 14),
              const SizedBox(width: 4),
              Text(item.createDateTime?.toString().substring(0, 19) ?? '',
                  style: const TextStyle(fontSize: 12)),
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
        ),
        onExpansionChanged: (expanded) async {
          if (expanded) await _loadPacketsForRecord(item);
        },
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, size: 20),
          onSelected: (value) {
            if (value == 'view')
              navigateToDetailPage(downloadConfigProvider, item);
            if (value == 'export')
              exportToExcel(downloadConfigProvider, items: [item]);
            if (value == 'delete') deleteSingleRecord(item);
          },
          itemBuilder: (context) => [
            PopupMenuItem(
                value: 'view',
                child: Row(children: [
                  const Icon(Icons.fullscreen, size: 18),
                  const SizedBox(width: 8),
                  Text(lang.translate('common.view_detail'))
                ])),
            PopupMenuItem(
                value: 'export',
                child: Row(children: [
                  const Icon(Icons.download, size: 18),
                  const SizedBox(width: 8),
                  Text(lang.translate('report.export'))
                ])),
            PopupMenuItem(
                value: 'delete',
                child: Row(children: [
                  const Icon(Icons.delete, size: 18, color: Colors.red),
                  const SizedBox(width: 8),
                  Text(lang.translate('report.delete'),
                      style: const TextStyle(color: Colors.red))
                ])),
          ],
        ),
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
                color: Theme.of(context)
                    .colorScheme
                    .surfaceVariant
                    .withOpacity(0.3),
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
