import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../../services/database/app_database.dart';

class DataInspectionWidget1 extends StatefulWidget {
  const DataInspectionWidget1({Key? key}) : super(key: key);

  @override
  State<DataInspectionWidget1> createState() => _DataInspectionWidget1State();
}

class _DataInspectionWidget1State extends State<DataInspectionWidget1> {
  final TextEditingController _startTimeController = TextEditingController();
  final TextEditingController _endTimeController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  DateTime? startTime;
  DateTime? endTime;
  List<DataInspectionRecordEntity> dataList = [];
  Set<String> selectedItems = {};
  bool isLoading = false;
  bool isLoadingMore = false;
  bool hasMoreData = true;
  int currentPage = 0;
  final int pageSize = 20;
  int totalCount = 0;
  bool isQueryPanelExpanded = false;

  final AppDatabase _database = AppDatabase();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _startTimeController.dispose();
    _endTimeController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      if (!isLoadingMore && hasMoreData) {
        _loadMoreData();
      }
    }
  }

  Future<void> _selectDateTime(BuildContext context, bool isStartTime) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );

    if (picked != null) {
      final TimeOfDay? timePicked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );

      if (timePicked != null) {
        final selectedDateTime = DateTime(
          picked.year,
          picked.month,
          picked.day,
          timePicked.hour,
          timePicked.minute,
        );

        setState(() {
          if (isStartTime) {
            startTime = selectedDateTime;
            _startTimeController.text =
                '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')} ${timePicked.format(context)}';
          } else {
            endTime = selectedDateTime;
            _endTimeController.text =
                '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')} ${timePicked.format(context)}';
          }
        });
      }
    }
  }

  Future<void> _queryData({bool isRefresh = true}) async {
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
      // 获取总数（仅在刷新时）
      if (isRefresh) {
        totalCount = await _database.getDataInspectionRecordsCount(
          startTime: startTime,
          endTime: endTime,
          searchKeyword: _searchController.text.trim().isEmpty
              ? null
              : _searchController.text.trim(),
        );
      }

      // 分页查询
      final results = await _database.queryDataInspectionRecordsPaginated(
        startTime: startTime,
        endTime: endTime,
        searchKeyword: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
        page: currentPage,
        pageSize: pageSize,
      );

      setState(() {
        if (isRefresh) {
          dataList = results;
          selectedItems.clear();
          isQueryPanelExpanded = false; // 查询后自动折叠面板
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('查询失败: $e')));
      }
    } finally {
      setState(() {
        isLoading = false;
        isLoadingMore = false;
      });
    }
  }

  Future<void> _loadMoreData() async {
    if (!hasMoreData || isLoadingMore) return;

    currentPage++;
    await _queryData(isRefresh: false);
  }

  void _resetFilters() {
    setState(() {
      _startTimeController.clear();
      _endTimeController.clear();
      _searchController.clear();
      startTime = null;
      endTime = null;
      dataList.clear();
      selectedItems.clear();
      currentPage = 0;
      hasMoreData = true;
      totalCount = 0;
    });
  }

  Future<void> _exportToExcel() async {
    if (dataList.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('没有数据可导出')));
      return;
    }

    try {
      var excel = Excel.createExcel();
      Sheet sheetObject = excel['巡检记录'];

      // 添加表头
      sheetObject.appendRow([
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
      ]);

      // 添加数据
      for (var record in dataList) {
        if (record.points != null && record.points!.isNotEmpty) {
          for (var point in record.points!) {
            if (point.packets != null && point.packets!.isNotEmpty) {
              for (var packet in point.packets!) {
                sheetObject.appendRow([
                  TextCellValue(record.inspecetionName ?? ''),
                  TextCellValue(
                    record.inspectionTime?.toString().substring(0, 19) ?? '',
                  ),
                  TextCellValue(record.inspecetionPerson ?? ''),
                  TextCellValue(record.inspecetionMark ?? ''),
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
              sheetObject.appendRow([
                TextCellValue(record.inspecetionName ?? ''),
                TextCellValue(
                  record.inspectionTime?.toString().substring(0, 19) ?? '',
                ),
                TextCellValue(record.inspecetionPerson ?? ''),
                TextCellValue(record.inspecetionMark ?? ''),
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
          sheetObject.appendRow([
            TextCellValue(record.inspecetionName ?? ''),
            TextCellValue(
              record.inspectionTime?.toString().substring(0, 19) ?? '',
            ),
            TextCellValue(record.inspecetionPerson ?? ''),
            TextCellValue(record.inspecetionMark ?? ''),
            TextCellValue(''),
            TextCellValue(''),
            TextCellValue(''),
            TextCellValue(''),
            TextCellValue(''),
            TextCellValue(''),
          ]);
        }
      }

      // 保存文件
      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final filePath = '${directory.path}/data_inspection_$timestamp.xlsx';

      File(filePath)
        ..createSync(recursive: true)
        ..writeAsBytesSync(excel.encode()!);

      // 分享到微信
      await Share.shareXFiles(
        [XFile(filePath)],
        subject: '巡检记录',
        text: '共导出 ${dataList.length} 条记录',
      );

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('导出成功，请选择分享方式')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('导出失败: $e')));
      }
    }
  }

  Future<void> _deleteSelected() async {
    if (selectedItems.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请先选择要删除的数据')));
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定要删除选中的 ${selectedItems.length} 条记录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确定'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _database.deleteDataInspectionRecords(selectedItems.toList());
        await _queryData();
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('删除成功')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('删除失败: $e')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 可折叠的查询条件区域
        Card(
          margin: const EdgeInsets.all(8.0),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.filter_list),
                title: const Text('查询条件'),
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
                              controller: _startTimeController,
                              decoration: const InputDecoration(
                                labelText: '开始时间',
                                suffixIcon: Icon(Icons.calendar_today),
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              readOnly: true,
                              onTap: () => _selectDateTime(context, true),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _endTimeController,
                              decoration: const InputDecoration(
                                labelText: '结束时间',
                                suffixIcon: Icon(Icons.calendar_today),
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              readOnly: true,
                              onTap: () => _selectDateTime(context, false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _searchController,
                        decoration: const InputDecoration(
                          labelText: '关键词搜索',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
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
                            onPressed: isLoading ? null : () => _queryData(),
                            icon: const Icon(Icons.search, size: 18),
                            label: const Text('查询'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _resetFilters,
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('重置'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _exportToExcel,
                            icon: const Icon(Icons.download, size: 18),
                            label: const Text('导出'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _deleteSelected,
                            icon: const Icon(Icons.delete, size: 18),
                            label: const Text('删除'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // 数据统计信息
        if (dataList.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '共 $totalCount 条，已显示 ${dataList.length} 条',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (selectedItems.isNotEmpty)
                  Chip(
                    label: Text('已选 ${selectedItems.length} 条'),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () {
                      setState(() {
                        selectedItems.clear();
                      });
                    },
                  ),
              ],
            ),
          ),

        // 数据列表区域
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : dataList.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 64,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '暂无数据',
                        style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(8),
                  itemCount: dataList.length + (hasMoreData ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == dataList.length) {
                      return Container(
                        padding: const EdgeInsets.all(16.0),
                        child: Center(
                          child: isLoadingMore
                              ? const CircularProgressIndicator()
                              : const Text('已加载全部数据'),
                        ),
                      );
                    }

                    final item = dataList[index];
                    final isSelected = selectedItems.contains(item.uid);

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
                            });
                          },
                        ),
                        title: Text(
                          item.inspecetionName ?? '未命名巡检',
                          style: const TextStyle(fontWeight: FontWeight.bold),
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
                                    item.inspectionTime?.toString().substring(
                                          0,
                                          19,
                                        ) ??
                                        '',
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
                        children:
                            item.points
                                ?.map(
                                  (point) => ExpansionTile(
                                    leading: const Icon(
                                      Icons.location_on,
                                      size: 20,
                                    ),
                                    title: Text(
                                      point.pointName ?? '未命名测试点',
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                    subtitle:
                                        point.pointMark != null &&
                                            point.pointMark!.isNotEmpty
                                        ? Text(
                                            point.pointMark!,
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          )
                                        : null,
                                    children:
                                        point.packets
                                            ?.map(
                                              (packet) => ListTile(
                                                dense: true,
                                                leading: const Icon(
                                                  Icons.data_usage,
                                                  size: 18,
                                                ),
                                                title: Text(
                                                  packet.mtName ?? '',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  '${packet.uniteName ?? ''}: ${packet.value ?? ''}',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                trailing: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      packet.createTime
                                                              ?.toString()
                                                              .substring(
                                                                11,
                                                                19,
                                                              ) ??
                                                          '',
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                      ),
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
                                                          builder: (context) => AlertDialog(
                                                            title: const Text(
                                                              '确认删除',
                                                            ),
                                                            content: const Text(
                                                              '确定要删除这条子数据吗？',
                                                            ),
                                                            actions: [
                                                              TextButton(
                                                                onPressed: () =>
                                                                    Navigator.of(
                                                                      context,
                                                                    ).pop(
                                                                      false,
                                                                    ),
                                                                child:
                                                                    const Text(
                                                                      '取消',
                                                                    ),
                                                              ),
                                                              TextButton(
                                                                onPressed: () =>
                                                                    Navigator.of(
                                                                      context,
                                                                    ).pop(true),
                                                                child:
                                                                    const Text(
                                                                      '确定',
                                                                    ),
                                                                style: TextButton.styleFrom(
                                                                  foregroundColor:
                                                                      Colors
                                                                          .red,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        );

                                                        if (confirmed == true) {
                                                          try {
                                                            await _database
                                                                .deleteDataInspectionPackets(
                                                                  [packet.uid!],
                                                                );
                                                            await _queryData();
                                                            if (mounted) {
                                                              ScaffoldMessenger.of(
                                                                context,
                                                              ).showSnackBar(
                                                                const SnackBar(
                                                                  content: Text(
                                                                    '删除成功',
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
                                                                    '删除失败: $e',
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
                                .toList() ??
                            [],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
