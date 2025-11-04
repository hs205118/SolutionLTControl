import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../../services/database/app_database.dart';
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
  final AppDatabase _database = AppDatabase();
  // 记录展开时的加载与错误状态
  final Set<String> _loadingRecordIds = {};
  final Set<String> _loadedRecordIds = {};
  final Map<String, String> _loadErrors = {};
  // 记录展开状态
  final Set<String> _expandedRecordIds = {};

  @override
  Future<int> getRecordsCount({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async {
    return await _database.getDataInspectionRecordsCount(
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
    );
  }

  @override
  Future<List<DataInspectionRecordEntity>> queryRecordsPaginated({
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) async {
    // 仅查询记录基本信息（不带 points 和 packets）
    final results = await _database.queryDataInspectionRecordsBasic(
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
    await _database.deleteDataInspectionRecords(uids);
  }

  @override
  Future<void> deletePacket(String packetUid) async {
    await _database.deleteDataInspectionPackets([packetUid]);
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
      TextCellValue(lang.translate('data_inspection.header.remark')),
      TextCellValue(lang.translate('data_inspection.header.point')),
      TextCellValue(lang.translate('data_inspection.header.point_remark')),
      TextCellValue(lang.translate('data_inspection.header.measure_item')),
      TextCellValue(lang.translate('data_inspection.header.unit')),
      TextCellValue(lang.translate('data_inspection.header.value')),
      TextCellValue(lang.translate('data_inspection.header.measure_time')),
    ];
  }

  @override
  List<List<CellValue>> getExcelRowsForItem(DataInspectionRecordEntity item) {
    final rows = <List<CellValue>>[];

    if (item.points != null && item.points!.isNotEmpty) {
      for (var point in item.points!) {
        if (point.packets != null && point.packets!.isNotEmpty) {
          for (var packet in point.packets!) {
            rows.add([
              TextCellValue(item.inspecetionName ?? ''),
              TextCellValue(
                item.inspectionTime?.toString().substring(0, 19) ?? '',
              ),
              TextCellValue(item.inspecetionPerson ?? ''),
              TextCellValue(item.inspecetionMark ?? ''),
              TextCellValue(point.pointName ?? ''),
              TextCellValue(point.pointMark ?? ''),
              TextCellValue(packet.mtName ?? ''),
              TextCellValue(packet.uniteName ?? ''),
              TextCellValue(packet.value?.toString() ?? ''),
              TextCellValue(
                packet.createTime?.toString().substring(0, 19) ?? '',
              ),
            ]);
          }
        } else {
          rows.add([
            TextCellValue(item.inspecetionName ?? ''),
            TextCellValue(
              item.inspectionTime?.toString().substring(0, 19) ?? '',
            ),
            TextCellValue(item.inspecetionPerson ?? ''),
            TextCellValue(item.inspecetionMark ?? ''),
            TextCellValue(point.pointName ?? ''),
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
        TextCellValue(item.inspecetionName ?? ''),
        TextCellValue(item.inspectionTime?.toString().substring(0, 19) ?? ''),
        TextCellValue(item.inspecetionPerson ?? ''),
        TextCellValue(item.inspecetionMark ?? ''),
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

  Future<void> _loadPointsForRecord(DataInspectionRecordEntity item) async {
    if (_loadedRecordIds.contains(item.uid) ||
        _loadingRecordIds.contains(item.uid)) {
      return;
    }
    setState(() {
      _loadingRecordIds.add(item.uid);
      _loadErrors.remove(item.uid);
    });
    try {
      final points = await _database.getDataInspectionPointsById(item.uid);
      if (!mounted) return;
      setState(() {
        // 将明细写回到该记录
        item.points = points;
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
  void navigateToDetailPage(DataInspectionRecordEntity item) {
    Navigator.push(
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
          onExport: () => exportToExcel(items: [item]),
          onPacketDelete: (packetUid) async {
            await deletePacket(packetUid);
            // 重新加载该记录的详情
            _loadedRecordIds.remove(item.uid);
            await _loadPointsForRecord(item);
          },
        ),
      ),
    ).then((_) => queryData());
  }

  @override
  Widget buildListItem(
    BuildContext context,
    DataInspectionRecordEntity item,
    bool isSelected,
  ) {
    final lang = context.watch<DownloadLanguageProvider>();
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
                item.inspecetionName ??
                    lang.translate('data_inspection.unnamed_inspection'),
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
                    item.inspectionTime?.toString().substring(0, 19) ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.person, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    item.inspecetionPerson ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              if (item.inspecetionMark != null &&
                  item.inspecetionMark!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Row(
                    children: [
                      const Icon(Icons.note, size: 14),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          item.inspecetionMark!,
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
            // 展开时按需加载该记录的明细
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
                    onPressed: () => _loadPointsForRecord(item),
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
                title: Text(
                  point.pointName ??
                      lang.translate('data_inspection.unnamed_point'),
                  style: const TextStyle(fontSize: 14),
                ),
                subtitle: point.pointMark != null && point.pointMark!.isNotEmpty
                    ? Text(
                        point.pointMark!,
                        style: const TextStyle(fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : null,
                children: point.packets
                        ?.map(
                          (packet) => ListTile(
                            dense: true,
                            leading: const Icon(Icons.data_usage, size: 18),
                            title: Text(
                              packet.mtName ?? '',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              '${packet.uniteName ?? ''}: ${packet.value ?? ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  packet.createTime
                                          ?.toString()
                                          .substring(11, 19) ??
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
                                          lang.translate(
                                            'report.confirm_delete',
                                          ),
                                        ),
                                        content: Text(
                                          lang.translate(
                                            'data_collection.confirm_delete_packet',
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.of(
                                              dialogCtx,
                                            ).pop(false),
                                            child: Text(
                                              lang.translate('cancel'),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () => Navigator.of(
                                              dialogCtx,
                                            ).pop(true),
                                            style: TextButton.styleFrom(
                                              foregroundColor: Colors.red,
                                            ),
                                            child: Text(
                                              lang.translate('confirm'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (confirmed == true) {
                                      try {
                                        await deletePacket(packet.uid);
                                        // 重新加载该记录的详情，保持展开状态
                                        _loadedRecordIds.remove(item.uid);
                                        await _loadPointsForRecord(item);
                                        if (mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                lang.translate(
                                                  'report.delete_success',
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      } catch (e) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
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

  // 重写 selectDateTime 方法，只选择日期
  @override
  Future<void> selectDateTime(BuildContext context, bool isStartTime) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );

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
}
