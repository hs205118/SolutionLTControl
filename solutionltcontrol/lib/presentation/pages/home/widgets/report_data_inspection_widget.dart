import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:typed_data';
import '../../../../data/entity/data_collection_record_entity.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../../services/database/app_database.dart';

class DataInspectionWidget extends StatefulWidget {
  const DataInspectionWidget({Key? key}) : super(key: key);

  @override
  State<DataInspectionWidget> createState() => _DataInspectionWidgetState();
}

class _DataInspectionWidgetState extends State<DataInspectionWidget> {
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
        //_loadMoreData();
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

  Future<void> _queryData() async {
    setState(() {
      isLoading = true;
    });

    try {
      final results = await _database.queryDataInspectionRecords(
        startTime: startTime,
        endTime: endTime,
        searchKeyword: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
      );

      setState(() {
        dataList = results;
        selectedItems.clear();
      });
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('查询失败: $e')));
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  void _resetFilters() {
    setState(() {
      _startTimeController.clear();
      _endTimeController.clear();
      _searchController.clear();
      startTime = null;
      endTime = null;
    });
  }

  Future<void> _exportToExcel() async {
    // 实现导出到Excel的逻辑
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('导出功能待实现')));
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
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _database.deleteDataInspectionRecords(selectedItems.toList());
        await _queryData();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('删除成功')));
      } catch (e) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('删除失败: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          // 查询条件区域
          Card(
            child: Padding(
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
                          ),
                          readOnly: true,
                          onTap: () => _selectDateTime(context, true),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextField(
                          controller: _endTimeController,
                          decoration: const InputDecoration(
                            labelText: '结束时间',
                            suffixIcon: Icon(Icons.calendar_today),
                          ),
                          readOnly: true,
                          onTap: () => _selectDateTime(context, false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      labelText: '搜索框',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ElevatedButton.icon(
                        onPressed: isLoading ? null : _queryData,
                        icon: const Icon(Icons.search),
                        label: const Text('查询'),
                      ),
                      ElevatedButton.icon(
                        onPressed: _resetFilters,
                        icon: const Icon(Icons.refresh),
                        label: const Text('重置'),
                      ),
                      ElevatedButton.icon(
                        onPressed: _exportToExcel,
                        icon: const Icon(Icons.download),
                        label: const Text('导出Excel'),
                      ),
                      ElevatedButton.icon(
                        onPressed: _deleteSelected,
                        icon: const Icon(Icons.delete),
                        label: const Text('删除选中'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 数据列表区域
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : dataList.isEmpty
                ? const Center(child: Text('暂无数据'))
                : ListView.builder(
                    itemCount: dataList.length,
                    itemBuilder: (context, index) {
                      final item = dataList[index];
                      final isSelected = selectedItems.contains(item.uid);

                      return Card(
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
                          title: Text('巡检名称: ${item.inspecetionName ?? ''}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '时间: ${item.inspectionTime?.toString().substring(0, 19) ?? ''}',
                              ),
                              Text('巡检人: ${item.inspecetionPerson ?? ''}'),
                              Text('巡检备注: ${item.inspecetionMark ?? ''}'),
                            ],
                          ),
                          children:
                              item.points
                                  ?.map(
                                    (point) => ExpansionTile(
                                      title: Text(
                                        '测试点: ${point.pointName ?? ''}',
                                      ),
                                      subtitle: Text(
                                        '备注: ${point.pointMark ?? ''}',
                                      ),
                                      children:
                                          point.packets
                                              ?.map(
                                                (packet) => ListTile(
                                                  title: Text(
                                                    packet.mtName ?? '',
                                                  ),
                                                  subtitle: Text(
                                                    '${packet.uniteName ?? ''}: ${packet.value ?? ''}',
                                                  ),
                                                  trailing: Text(
                                                    packet.createTime
                                                            ?.toString()
                                                            .substring(0, 19) ??
                                                        '',
                                                  ),
                                                  leading: IconButton(
                                                    icon: const Icon(
                                                      Icons.delete,
                                                      color: Colors.red,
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
                                                                  ).pop(false),
                                                              child: const Text(
                                                                '取消',
                                                              ),
                                                            ),
                                                            TextButton(
                                                              onPressed: () =>
                                                                  Navigator.of(
                                                                    context,
                                                                  ).pop(true),
                                                              child: const Text(
                                                                '确定',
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
                                                          ScaffoldMessenger.of(
                                                            context,
                                                          ).showSnackBar(
                                                            const SnackBar(
                                                              content: Text(
                                                                '删除成功',
                                                              ),
                                                            ),
                                                          );
                                                        } catch (e) {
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
                                                    },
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
      ),
    );
  }
}
