import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import '../../../../data/entity/data_collection_record_entity.dart';
import '../../../../services/database/app_database.dart';
import 'base_data_query_widget.dart';
import 'data_collection_detail_page.dart';

class DataCollectionWidget
    extends BaseDataQueryWidget<DataCollectionRecordEntity> {
  const DataCollectionWidget({super.key});

  @override
  State<DataCollectionWidget> createState() => _DataCollectionWidgetState();
}

class _DataCollectionWidgetState
    extends
        BaseDataQueryState<DataCollectionRecordEntity, DataCollectionWidget> {
  final AppDatabase _database = AppDatabase();

  @override
  Future<int> getRecordsCount({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    return await _database.getDataCollectionRecordsCount(
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
    );
  }

  @override
  Future<List<DataCollectionRecordEntity>> queryRecordsPaginated({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) async {
    final results = await _database.queryDataCollectionRecords(
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      page: page,
      pageSize: pageSize,
    );

    return results.where((item) => item.subDataCount > 0).toList();
  }

  @override
  Future<void> deleteRecords(List<String> uids) async {
    await _database.deleteDataCollectionRecords(uids);
  }

  @override
  Future<void> deletePacket(String packetUid) async {
    await _database.deleteDataCollectionPackets([packetUid]);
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
      TextCellValue(lang.translate('data_collection.header.device_name')),
      TextCellValue(lang.translate('data_collection.header.material_name')),
      TextCellValue(lang.translate('data_collection.header.created_at')),
      TextCellValue(lang.translate('data_collection.header.sub_data_count')),
      TextCellValue(lang.translate('data_collection.header.measure_item')),
      TextCellValue(lang.translate('data_collection.header.unit')),
      TextCellValue(lang.translate('data_collection.header.value')),
      TextCellValue(lang.translate('data_collection.header.measure_time')),
    ];
  }

  @override
  List<List<CellValue>> getExcelRowsForItem(DataCollectionRecordEntity item) {
    final rows = <List<CellValue>>[];

    if (item.packets != null && item.packets!.isNotEmpty) {
      for (var packet in item.packets!) {
        rows.add([
          TextCellValue(item.deviceName),
          TextCellValue(item.materialName),
          TextCellValue(item.createTime?.toString().substring(0, 19) ?? ''),
          TextCellValue(item.subDataCount.toString()),
          TextCellValue(packet.mtName ?? ''),
          TextCellValue(packet.uniteName ?? ''),
          TextCellValue(packet.value?.toString() ?? ''),
          TextCellValue(packet.createTime?.toString().substring(0, 19) ?? ''),
        ]);
      }
    } else {
      rows.add([
        TextCellValue(item.deviceName),
        TextCellValue(item.materialName),
        TextCellValue(item.createTime?.toString().substring(0, 19) ?? ''),
        TextCellValue(item.subDataCount.toString()),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
      ]);
    }

    return rows;
  }

  @override
  void navigateToDetailPage(DataCollectionRecordEntity item) {
    Navigator.push(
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
          onExport: () => exportToExcel(items: [item]),
          onPacketDelete: (packetUid) async {
            await deletePacket(packetUid);
            await queryData();
          },
        ),
      ),
    ).then((_) => queryData());
  }

  @override
  Widget buildListItem(
    BuildContext context,
    DataCollectionRecordEntity item,
    bool isSelected,
  ) {
    final lang = context.watch<DownloadLanguageProvider>();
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
                item.deviceName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (value) {
                switch (value) {
                  case 'view':
                    navigateToDetailPage(item);
                    break;
                  case 'export':
                    exportToExcel(items: [item]);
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
                  value: 'export',
                  child: Row(
                    children: [
                      const Icon(Icons.download, size: 18),
                      const SizedBox(width: 8),
                      Text(lang.translate('report.export')),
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
                    item.createTime?.toString().substring(0, 19) ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.category, size: 14),
                  const SizedBox(width: 4),
                  Text(item.materialName, style: const TextStyle(fontSize: 12)),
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
        onExpansionChanged: (expanded) {
          if (!expanded && selectedItems.isNotEmpty) {
            setState(() {
              isQueryPanelExpanded = true;
            });
          }
        },
        children:
            item.packets
                ?.map(
                  (packet) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.data_usage, size: 20),
                    title: Text(packet.mtName ?? ''),
                    subtitle: Text(
                      '${packet.uniteName ?? ''}: ${packet.value ?? ''}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          packet.createTime?.toString().substring(11, 19) ?? '',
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
                                    child: Text(lang.translate('cancel')),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogCtx).pop(true),
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.red,
                                    ),
                                    child: Text(lang.translate('confirm')),
                                  ),
                                ],
                              ),
                            );

                            if (confirmed == true) {
                              try {
                                await deletePacket(packet.uid);
                                await queryData();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        lang.translate('report.delete_success'),
                                      ),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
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
                          },
                        ),
                      ],
                    ),
                  ),
                )
                .toList() ??
            [],
      ),
    );
  }
}
