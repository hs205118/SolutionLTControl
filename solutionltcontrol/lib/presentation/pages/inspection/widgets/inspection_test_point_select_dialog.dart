// 树形选择对话框
import 'package:flutter/material.dart';

import '../../../../data/entity/data_inspection_record_entity.dart';

// 选择结果类
class InspectionSelectionResult {
  final String recordUid;
  final String recordName;
  final List<String> pointUids;
  final List<String> pointNames;

  InspectionSelectionResult({
    required this.recordUid,
    required this.recordName,
    required this.pointUids,
    required this.pointNames,
  });

  @override
  String toString() {
    return 'Record: $recordName (ID: $recordUid)\n'
        'Points: ${pointNames.join(", ")} (${pointUids.length} selected)';
  }
}

class InspectionTreeDialog extends StatefulWidget {
  final List<DataInspectionRecordEntity> records;

  const InspectionTreeDialog({Key? key, required this.records})
    : super(key: key);

  @override
  State<InspectionTreeDialog> createState() => _InspectionTreeDialogState();

  // 静态方法：显示对话框
  static Future<InspectionSelectionResult?> show({
    required BuildContext context,
    required Future<List<DataInspectionRecordEntity>?> Function() fetchRecords,
  }) async {
    try {
      // 显示加载对话框
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('正在加载巡检记录...'),
                ],
              ),
            ),
          ),
        ),
      );

      // 获取数据
      final records = await fetchRecords();

      // 关闭加载对话框
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      // 检查数据
      if (records == null || records.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('暂无巡检记录')));
        }
        return null;
      }

      // 显示选择对话框
      if (context.mounted) {
        return await showDialog<InspectionSelectionResult>(
          context: context,
          barrierDismissible: false,
          builder: (context) => InspectionTreeDialog(records: records),
        );
      }

      return null;
    } catch (e) {
      // 关闭可能存在的加载对话框
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('加载失败: $e')));
      }
      return null;
    }
  }
}

class _InspectionTreeDialogState extends State<InspectionTreeDialog> {
  DataInspectionRecordEntity? selectedRecord;
  Set<String> selectedPointUids = {};
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    // 默认选中第一个记录
    if (widget.records.isNotEmpty) {
      _selectRecord(widget.records.first);
    }
  }

  void _selectRecord(DataInspectionRecordEntity record) {
    setState(() {
      selectedRecord = record;
      errorMessage = null;

      // 清空之前的选择
      selectedPointUids.clear();

      // 默认全选当前记录的所有巡检点
      if (record.points != null) {
        for (var point in record.points!) {
          if (point.uid != null) {
            selectedPointUids.add(point.uid!);
          }
        }
      }
    });
  }

  void _togglePoint(String pointUid) {
    setState(() {
      errorMessage = null;
      if (selectedPointUids.contains(pointUid)) {
        selectedPointUids.remove(pointUid);
      } else {
        selectedPointUids.add(pointUid);
      }
    });
  }

  void _toggleAllPoints(bool selectAll) {
    setState(() {
      errorMessage = null;
      if (selectAll) {
        // 全选
        if (selectedRecord?.points != null) {
          for (var point in selectedRecord!.points!) {
            if (point.uid != null) {
              selectedPointUids.add(point.uid!);
            }
          }
        }
      } else {
        // 全不选
        selectedPointUids.clear();
      }
    });
  }

  void _confirm() {
    // 验证：必须选中一个记录
    if (selectedRecord == null) {
      setState(() {
        errorMessage = '请选择一个巡检记录';
      });
      return;
    }

    // 验证：至少选中一个巡检点
    if (selectedPointUids.isEmpty) {
      setState(() {
        errorMessage = '请至少选择一个巡检点';
      });
      return;
    }

    // 获取选中的巡检点名称
    List<String> pointNames = [];
    if (selectedRecord!.points != null) {
      for (var point in selectedRecord!.points!) {
        if (point.uid != null && selectedPointUids.contains(point.uid!)) {
          pointNames.add(point.pointName ?? '未命名巡检点');
        }
      }
    }

    // 返回结果
    final result = InspectionSelectionResult(
      recordUid: selectedRecord!.uid ?? '',
      recordName: selectedRecord!.inspecetionName ?? '未命名记录',
      pointUids: selectedPointUids.toList(),
      pointNames: pointNames,
    );

    Navigator.of(context).pop(result);
  }

  String _getStatusText(int? status) {
    switch (status) {
      case 0:
        return '监测中';
      case 1:
        return '已完成';
      default:
        return '未知';
    }
  }

  Color _getStatusColor(int? status) {
    switch (status) {
      case 0:
        return Colors.orange;
      case 1:
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.8,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题栏
            Row(
              children: [
                const Icon(Icons.assignment, size: 28, color: Colors.blue),
                const SizedBox(width: 12),
                const Text(
                  '选择巡检记录',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const Divider(),

            // 错误提示
            if (errorMessage != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning, color: Colors.red, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        errorMessage!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              ),

            // 主体内容
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 左侧：巡检记录列表（一级）
                  Expanded(
                    flex: 2,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(8),
                                topRight: Radius.circular(8),
                              ),
                            ),
                            child: const Text(
                              '巡检记录（单选）',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: ListView.builder(
                              itemCount: widget.records.length,
                              itemBuilder: (context, index) {
                                final record = widget.records[index];
                                final isSelected =
                                    selectedRecord?.uid == record.uid;

                                return Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.blue.withOpacity(0.1)
                                        : null,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isSelected
                                          ? Colors.blue
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: RadioListTile<String>(
                                    value: record.uid ?? '',
                                    groupValue: selectedRecord?.uid ?? '',
                                    onChanged: (_) => _selectRecord(record),
                                    title: Text(
                                      record.inspecetionName ?? '未命名记录',
                                      style: TextStyle(
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (record.inspectionTime != null)
                                          Text(
                                            '时间: ${_formatDateTime(record.inspectionTime!)}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        if (record.location != null)
                                          Text(
                                            '地点: ${record.location}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: _getStatusColor(
                                                  record.inspectionStatue,
                                                ).withOpacity(0.2),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                _getStatusText(
                                                  record.inspectionStatue,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: _getStatusColor(
                                                    record.inspectionStatue,
                                                  ),
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              '${record.points?.length ?? 0} 个巡检点',
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(width: 16),

                  // 右侧：巡检点列表（二级）
                  Expanded(
                    flex: 3,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(8),
                                topRight: Radius.circular(8),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Text(
                                  '巡检点（多选）',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const Spacer(),
                                if (selectedRecord?.points != null &&
                                    selectedRecord!.points!.isNotEmpty)
                                  Row(
                                    children: [
                                      TextButton.icon(
                                        icon: const Icon(
                                          Icons.select_all,
                                          size: 18,
                                        ),
                                        label: const Text('全选'),
                                        onPressed: () => _toggleAllPoints(true),
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                        ),
                                      ),
                                      TextButton.icon(
                                        icon: const Icon(
                                          Icons.deselect,
                                          size: 18,
                                        ),
                                        label: const Text('全不选'),
                                        onPressed: () =>
                                            _toggleAllPoints(false),
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: selectedRecord == null
                                ? const Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.arrow_back,
                                          size: 48,
                                          color: Colors.grey,
                                        ),
                                        SizedBox(height: 16),
                                        Text(
                                          '请先选择左侧的巡检记录',
                                          style: TextStyle(
                                            color: Colors.grey,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : (selectedRecord!.points == null ||
                                      selectedRecord!.points!.isEmpty)
                                ? const Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.location_off,
                                          size: 48,
                                          color: Colors.grey,
                                        ),
                                        SizedBox(height: 16),
                                        Text(
                                          '该巡检记录暂无巡检点',
                                          style: TextStyle(
                                            color: Colors.grey,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount: selectedRecord!.points!.length,
                                    itemBuilder: (context, index) {
                                      final point =
                                          selectedRecord!.points![index];
                                      final isSelected =
                                          point.uid != null &&
                                          selectedPointUids.contains(
                                            point.uid!,
                                          );

                                      return Container(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? Colors.green.withOpacity(0.1)
                                              : null,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: isSelected
                                                ? Colors.green
                                                : Colors.grey.shade300,
                                          ),
                                        ),
                                        child: CheckboxListTile(
                                          value: isSelected,
                                          onChanged: point.uid != null
                                              ? (_) => _togglePoint(point.uid!)
                                              : null,
                                          title: Row(
                                            children: [
                                              Container(
                                                width: 32,
                                                height: 32,
                                                decoration: BoxDecoration(
                                                  color: Colors.blue.shade100,
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    '${point.pointOrder ?? index + 1}',
                                                    style: TextStyle(
                                                      color:
                                                          Colors.blue.shade700,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Text(
                                                  point.pointName ?? '未命名巡检点',
                                                  style: TextStyle(
                                                    fontWeight: isSelected
                                                        ? FontWeight.bold
                                                        : FontWeight.normal,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          subtitle: point.pointMark != null
                                              ? Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 44,
                                                      ),
                                                  child: Text(
                                                    point.pointMark!,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                                )
                                              : null,
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          // 底部统计
                          if (selectedRecord != null &&
                              selectedRecord!.points != null &&
                              selectedRecord!.points!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                border: Border(
                                  top: BorderSide(color: Colors.grey.shade300),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline,
                                    size: 16,
                                    color: Colors.blue,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '已选择 ${selectedPointUids.length} / ${selectedRecord!.points!.length} 个巡检点',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.blue,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 底部按钮
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _confirm,
                  icon: const Icon(Icons.check),
                  label: const Text('确认'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
