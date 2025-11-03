import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';

/// 数据查询Widget的抽象基类
abstract class BaseDataQueryWidget<T> extends StatefulWidget {
  const BaseDataQueryWidget({Key? key}) : super(key: key);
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
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  });

  Future<List<T>> queryRecordsPaginated({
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

  List<List<CellValue>> getExcelRowsForItem(T item);

  Widget buildListItem(BuildContext context, T item, bool isSelected);

  String getEmptyDataText() => '暂无数据';

  String getRecordTypeText();

  // 导航到详情页面
  void navigateToDetailPage(T item);

  // 公共方法
  Future<void> selectDateTime(BuildContext context, bool isStartTime) async {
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
            startTimeController.text =
                '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')} ${timePicked.format(context)}';
          } else {
            endTime = selectedDateTime;
            endTimeController.text =
                '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')} ${timePicked.format(context)}';
          }
        });
      }
    }
  }

  Future<void> queryData({bool isRefresh = true}) async {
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
        totalCount = await getRecordsCount(
          startTime: startTime,
          endTime: endTime,
          searchKeyword: searchController.text.trim().isEmpty
              ? null
              : searchController.text.trim(),
        );
      }

      final results = await queryRecordsPaginated(
        startTime: startTime,
        endTime: endTime,
        searchKeyword: searchController.text.trim().isEmpty
            ? null
            : searchController.text.trim(),
        page: currentPage,
        pageSize: pageSize,
      );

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
  }

  Future<void> exportToExcel({List<T>? items}) async {
    final exportList = items ?? dataList;

    if (exportList.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('没有数据可导出')));
      return;
    }

    try {
      var excel = Excel.createExcel();
      Sheet sheetObject = excel[getExcelSheetName()];

      sheetObject.appendRow(getExcelHeaders());

      for (var item in exportList) {
        final rows = getExcelRowsForItem(item);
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

      await Share.shareXFiles(
        [XFile(filePath)],
        subject: getRecordTypeText(),
        text: '共导出 ${exportList.length} 条记录',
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

  Future<void> deleteSelected() async {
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
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('确定'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await deleteRecords(selectedItems.toList());
        await queryData();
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

  Future<void> deleteSingleRecord(T item) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认删除'),
        content: const Text('确定要删除这条记录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('确定'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await deleteRecords([getItemUid(item)]);
        await queryData();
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

  void onSelectionChanged() {
    setState(() {
      // 当有选中项时自动展开查询面板
      if (selectedItems.isNotEmpty && !isQueryPanelExpanded) {
        isQueryPanelExpanded = true;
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
    return Card(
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
                          controller: startTimeController,
                          decoration: const InputDecoration(
                            labelText: '开始时间',
                            suffixIcon: Icon(Icons.calendar_today),
                            border: OutlineInputBorder(),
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
                          decoration: const InputDecoration(
                            labelText: '结束时间',
                            suffixIcon: Icon(Icons.calendar_today),
                            border: OutlineInputBorder(),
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
                        onPressed: isLoading ? null : () => queryData(),
                        icon: const Icon(Icons.search, size: 18),
                        label: const Text('查询'),
                      ),
                      OutlinedButton.icon(
                        onPressed: resetFilters,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('重置'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => exportToExcel(),
                        icon: const Icon(Icons.download, size: 18),
                        label: const Text('导出'),
                      ),
                      OutlinedButton.icon(
                        onPressed: deleteSelected,
                        icon: const Icon(Icons.delete, size: 18),
                        label: const Text('删除'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatisticsBar() {
    return Container(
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
    );
  }

  Widget _buildDataList() {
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
                  : const Text('已加载全部数据'),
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
