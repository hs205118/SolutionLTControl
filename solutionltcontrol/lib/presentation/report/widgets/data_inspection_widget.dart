import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../../services/database/app_database.dart';
import 'base_data_query_widget.dart';
import 'data_inspection_detail_page.dart';

class DataInspectionWidget
    extends BaseDataQueryWidget<DataInspectionRecordEntity> {
  const DataInspectionWidget({Key? key}) : super(key: key);

  @override
  State<DataInspectionWidget> createState() => _DataInspectionWidgetState();
}

class _DataInspectionWidgetState
    extends
        BaseDataQueryState<DataInspectionRecordEntity, DataInspectionWidget> {
  final AppDatabase _database = AppDatabase();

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
    return await _database.queryDataInspectionRecordsPaginated(
      startTime: startTime,
      endTime: endTime,
      searchKeyword: searchKeyword,
      page: page,
      pageSize: pageSize,
    );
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
  String getItemUid(DataInspectionRecordEntity item) => item.uid!;

  @override
  String getExcelFileName() => 'data_inspection';

  @override
  String getExcelSheetName() => '巡检记录';

  @override
  String getRecordTypeText() => '巡检记录';

  @override
  List<CellValue> getExcelHeaders() {
    return [
      TextCellValue('巡检名称'),
      TextCellValue('巡检时间'),
      TextCellValue('巡检人'),
      TextCellValue('巡检备注'),
      TextCellValue('测试点'),
      TextCellValue('测试点备注'),
      TextCellValue('测量项'),
      TextCellValue('单位'),
      TextCellValue('值'),
      TextCellValue('测量时间'),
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

  @override
  void navigateToDetailPage(DataInspectionRecordEntity item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DataInspectionDetailPage(
          record: item,
          onDelete: () async {
            await deleteSingleRecord(item);
            Navigator.pop(context);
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
    DataInspectionRecordEntity item,
    bool isSelected,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: isSelected ? 4 : 1,
      child: ExpansionTile(
        leading: Checkbox(
          value: isSelected,
          onChanged: (bool? value) {
            setState(() {
              if (value == true) {
                selectedItems.add(item.uid!);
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
                item.inspecetionName ?? '未命名巡检',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            // 单条记录操作按钮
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
                const PopupMenuItem(
                  value: 'view',
                  child: Row(
                    children: [
                      Icon(Icons.visibility, size: 18),
                      SizedBox(width: 8),
                      Text('查看详情'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'export',
                  child: Row(
                    children: [
                      Icon(Icons.download, size: 18),
                      SizedBox(width: 8),
                      Text('导出'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete, size: 18, color: Colors.red),
                      SizedBox(width: 8),
                      Text('删除', style: TextStyle(color: Colors.red)),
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
        onExpansionChanged: (expanded) {
          // 当展开/折叠时，如果有选中项则展开查询面板
          if (!expanded && selectedItems.isNotEmpty) {
            setState(() {
              isQueryPanelExpanded = true;
            });
          }
        },
        children:
            item.points
                ?.map(
                  (point) => ExpansionTile(
                    leading: const Icon(Icons.location_on, size: 20),
                    title: Text(
                      point.pointName ?? '未命名测试点',
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle:
                        point.pointMark != null && point.pointMark!.isNotEmpty
                        ? Text(
                            point.pointMark!,
                            style: const TextStyle(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    children:
                        point.packets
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
                                      packet.createTime?.toString().substring(
                                            11,
                                            19,
                                          ) ??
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
                                        final confirmed =
                                            await showDialog<bool>(
                                              context: context,
                                              builder: (context) => AlertDialog(
                                                title: const Text('确认删除'),
                                                content: const Text(
                                                  '确定要删除这条子数据吗？',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          context,
                                                        ).pop(false),
                                                    child: const Text('取消'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          context,
                                                        ).pop(true),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor:
                                                          Colors.red,
                                                    ),
                                                    child: const Text('确定'),
                                                  ),
                                                ],
                                              ),
                                            );

                                        if (confirmed == true) {
                                          try {
                                            await deletePacket(packet.uid!);
                                            await queryData();
                                            if (mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text('删除成功'),
                                                ),
                                              );
                                            }
                                          } catch (e) {
                                            if (mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text('删除失败: $e'),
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
                .toList() ??
            [],
      ),
    );
  }
}
