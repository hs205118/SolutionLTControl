// 树形选择对话框
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';

import '../../../../data/entity/data_inspection_point_entity.dart';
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

  // 1. 添加一个新的函数参数，用于根据记录ID获取巡检点
  final Future<List<DataInspectionPointEntity>?> Function(String recordId)
      fetchPoints;
  final DownloadLanguageProvider lang; // 添加 lang 参数

  const InspectionTreeDialog({
    super.key,
    required this.records,
    required this.fetchPoints,
    required this.lang, // 添加到构造函数
  });

  @override
  State<InspectionTreeDialog> createState() => _InspectionTreeDialogState();

  // 静态方法：显示对话框
  static Future<InspectionSelectionResult?> show({
    required DownloadLanguageProvider lang,
    required BuildContext context,
    required Future<List<DataInspectionRecordEntity>?> Function() fetchRecords,
    required Future<List<DataInspectionPointEntity>?> Function(String recordId)
        fetchPointsForRecord,
  }) async {
    BuildContext? loadingDialogContext;
    var loadingShown = false;
    Future<void> closeLoading() async {
      if (!loadingShown) return;
      try {
        if (loadingDialogContext != null) {
          Navigator.of(loadingDialogContext!, rootNavigator: true).pop();
        } else {
          // 兜底关闭最顶层对话框
          Navigator.of(context, rootNavigator: true).pop();
        }
      } catch (_) {
        // 忽略重复关闭或层级不匹配导致的异常
      } finally {
        loadingDialogContext = null;
        loadingShown = false;
        // 等待一帧，确保路由栈更新后再继续弹后续对话框
        await Future.delayed(const Duration(milliseconds: 10));
      }
    }

    try {
      // 显示加载对话框
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          loadingDialogContext = dialogContext;
          return Center(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(lang.translate('inspection_tree.loading_records')),
                  ],
                ),
              ),
            ),
          );
        },
      );
      loadingShown = true;

      // 获取数据
      final records = await fetchRecords();
      await closeLoading();

      // 检查数据
      if (records == null || records.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(
              content: Text(lang.translate('inspection_tree.no_records'))));
        }
        return null;
      }

      // 显示选择对话框
      if (context.mounted) {
        return await showDialog<InspectionSelectionResult>(
          context: context,
          barrierDismissible: false,
          builder: (context) => InspectionTreeDialog(
              records: records, fetchPoints: fetchPointsForRecord, lang: lang),
        );
      }

      return null;
    } catch (e) {
      await closeLoading();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('inspection_tree.load_failed_prefix')}: $e',
            ),
          ),
        );
      }
    }
    return null;
  }
}

class _InspectionTreeDialogState extends State<InspectionTreeDialog> {
  DataInspectionRecordEntity? selectedRecord;
  Set<String> selectedPointUids = {};
  String? errorMessage;

  // 用于存储从数据库动态加载的巡检点
  List<DataInspectionPointEntity> _currentPoints = [];
  // 用于控制右侧列表的加载动画
  bool _isLoadingPoints = false;
  // 用于显示右侧列表加载失败的错误信息
  String? _pointsErrorMessage;
  // 添加 lang 成员变量
  DownloadLanguageProvider get _lang => widget.lang;

  @override
  void initState() {
    super.initState();
    // 默认选中第一个记录
    if (widget.records.isNotEmpty) {
      _selectRecord(widget.records.first);
    }
  }

  void _selectRecord(DataInspectionRecordEntity record) async {
    // 如果点击的是同一个记录，则不重复加载
    if (selectedRecord?.uid == record.uid) return;

    setState(() {
      selectedRecord = record;
      _isLoadingPoints = true; // 开始加载，显示加载动画
      _pointsErrorMessage = null; // 清除旧的错误信息
      _currentPoints.clear(); // 清空旧的巡检点列表
      selectedPointUids.clear(); // 清空选择
      errorMessage = null;
    });

    try {
      // 使用从外部传入的 fetchPoints 函数来获取数据
      final points = await widget.fetchPoints(record.uid);
      if (mounted) {
        // 检查 widget 是否还在树中
        setState(() {
          _currentPoints = points ?? [];
          // 默认全选新加载的巡检点
          for (var point in _currentPoints) {
            if (point.uid != "") {
              selectedPointUids.add(point.uid);
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _pointsErrorMessage =
              '${_lang.translate('inspection_tree.load_points_failed_prefix')}: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingPoints = false; // 结束加载
        });
      }
    }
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
        // 从 _currentPoints 全选
        for (var point in _currentPoints) {
          if (point.uid != "") {
            selectedPointUids.add(point.uid);
          }
        }
      } else {
        selectedPointUids.clear();
      }
    });
  }

  void _confirm() {
    // 验证：必须选中一个记录
    if (selectedRecord == null) {
      setState(() {
        errorMessage = _lang.translate('inspection_tree.please_select_record');
      });
      return;
    }

    // 验证：至少选中一个巡检点
    if (selectedPointUids.isEmpty) {
      setState(() {
        errorMessage = _lang.translate('inspection_tree.please_select_point');
      });
      return;
    }

    // 获取选中的巡检点名称
    // 获取选中的巡检点名称，从 _currentPoints 读取
    List<String> pointNames = [];
    for (var point in _currentPoints) {
      if (point.uid != "" && selectedPointUids.contains(point.uid)) {
        pointNames.add(
          point.pointName ?? _lang.translate('data_inspection.unnamed_point'),
        );
      }
    }

    // 返回结果
    final result = InspectionSelectionResult(
      recordUid: selectedRecord!.uid,
      recordName: selectedRecord!.inspecetionName ??
          _lang.translate('inspection_tree.unnamed_record'),
      pointUids: selectedPointUids.toList(),
      pointNames: pointNames,
    );

    Navigator.of(context).pop(result);
  }

  String _getStatusText(int? status) {
    switch (status) {
      case 0:
        return _lang.translate('inspection_tree.status.monitoring');
      case 1:
        return _lang.translate('inspection_tree.status.completed');
      default:
        return _lang.translate('inspection_tree.status.unknown');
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
                Text(
                  _lang.translate('inspection_tree.select_record_title'),
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold),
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
                  color: Colors.red.withValues(alpha: 0.1),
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              // 1. 使用主题颜色，而不是固定的灰色
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer
                                  .withValues(alpha: 0.5),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(8),
                                topRight: Radius.circular(8),
                              ),
                            ),
                            child: Row(
                              // 2. 添加图标和文字，使其更具视觉吸引力
                              children: [
                                Icon(
                                  Icons.article_outlined,
                                  size: 18,
                                  // 3. 文字和图标颜色也使用主题色，保证可读性
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimaryContainer,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _lang.translate(
                                    'inspection_tree.records_single_select',
                                  ),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ],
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

                                return InkWell(
                                  onTap: () => _selectRecord(record),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Theme.of(context)
                                              .primaryColor
                                              .withOpacity(0.1)
                                          : null,
                                      border: Border(
                                        bottom: BorderSide(
                                          color: Colors.grey.shade300,
                                          width: 0.5,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        // Radio 按钮
                                        Radio<String>(
                                          value: record.uid,
                                          groupValue: selectedRecord?.uid,
                                          onChanged: (value) =>
                                              _selectRecord(record),
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        const SizedBox(width: 8),
                                        // 记录信息
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                record.inspecetionName ??
                                                    _lang.translate(
                                                        'inspection_tree.unnamed_record'),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color: isSelected
                                                      ? Theme.of(context)
                                                          .primaryColor
                                                      : null,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Row(
                                                children: [
                                                  Icon(
                                                    Icons.person,
                                                    size: 14,
                                                    color: Colors.grey[600],
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    record.inspecetionPerson ??
                                                        _lang.translate(
                                                            'common.none'),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.grey[600],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Icon(
                                                    Icons.access_time,
                                                    size: 14,
                                                    color: Colors.grey[600],
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Expanded(
                                                    child: Text(
                                                      record.inspectionTime
                                                              ?.toString()
                                                              .substring(
                                                                  0, 19) ??
                                                          _lang.translate(
                                                              'common.none'),
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: Colors.grey[600],
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (record.location != null &&
                                                  record.location!
                                                      .isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Row(
                                                  children: [
                                                    Icon(
                                                      Icons.location_on,
                                                      size: 14,
                                                      color: Colors.grey[600],
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Expanded(
                                                      child: Text(
                                                        record.location!,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              Colors.grey[600],
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                              const SizedBox(height: 4),
                                              // 状态标签
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: _getStatusColor(
                                                          record.dataStatus)
                                                      .withOpacity(0.2),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Text(
                                                  _getStatusText(
                                                      record.dataStatus),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: _getStatusColor(
                                                        record.dataStatus),
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ), // 垂直内边距可以小一些，因为按钮自带高度
                            decoration: BoxDecoration(
                              // 1. 使用与左侧一致的主题色
                              color: Theme.of(
                                context,
                              )
                                  .colorScheme
                                  .primaryContainer
                                  .withValues(alpha: 0.5),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(8),
                                topRight: Radius.circular(8),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.checklist_rtl,
                                  size: 18,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimaryContainer,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _lang.translate(
                                    'inspection_tree.points_multi_select',
                                  ),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimaryContainer,
                                  ),
                                ),
                                const Spacer(),
                                // 2. 使用 FilledButton.tonal 替代 TextButton，样式更美观
                                if (_currentPoints.isNotEmpty)
                                  Row(
                                    children: [
                                      FilledButton.tonalIcon(
                                        icon: const Icon(
                                          Icons.select_all,
                                          size: 16,
                                        ),
                                        label: Text(
                                          _lang.translate('common.select_all'),
                                        ),
                                        onPressed: () => _toggleAllPoints(true),
                                        style: FilledButton.styleFrom(
                                          textStyle: const TextStyle(
                                            fontSize: 12,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton.tonalIcon(
                                        icon: const Icon(
                                          Icons.deselect,
                                          size: 16,
                                        ),
                                        label: Text(
                                          _lang
                                              .translate('common.deselect_all'),
                                        ),
                                        onPressed: () =>
                                            _toggleAllPoints(false),
                                        style: FilledButton.styleFrom(
                                          textStyle: const TextStyle(
                                            fontSize: 12,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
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
                            child: () {
                              // 使用一个立即执行的匿名函数来返回不同的 Widget
                              if (_isLoadingPoints) {
                                return const Center(
                                  child: CircularProgressIndicator(),
                                );
                              }
                              if (_pointsErrorMessage != null) {
                                return Center(
                                  child: Text(
                                    _pointsErrorMessage!,
                                    style: const TextStyle(color: Colors.red),
                                  ),
                                );
                              }
                              if (selectedRecord == null) {
                                return Center(
                                  child: Text(
                                    _lang.translate(
                                      'inspection_tree.select_record_first',
                                    ),
                                  ),
                                );
                              }
                              if (_currentPoints.isEmpty) {
                                return Center(
                                  child: Text(
                                    _lang.translate(
                                      'inspection_tree.no_points_for_record',
                                    ),
                                  ),
                                );
                              }
                              // --- 核心修改：ListView.builder 的数据源现在是 _currentPoints ---
                              return ListView.builder(
                                itemCount: _currentPoints.length,
                                itemBuilder: (context, index) {
                                  final point = _currentPoints[index];
                                  final isSelected = point.uid != "" &&
                                      selectedPointUids.contains(point.uid);
                                  // ... (CheckboxListTile 的 UI 逻辑保持不变) ...
                                  return CheckboxListTile(
                                    value: isSelected,
                                    onChanged: point.uid != ""
                                        ? (_) => _togglePoint(point.uid)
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
                                                color: Colors.blue.shade700,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            point.pointName ??
                                                _lang.translate(
                                                  'data_inspection.unnamed_point',
                                                ),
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
                                            padding: const EdgeInsets.only(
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
                                  );
                                },
                              );
                            }(),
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
                                    _lang
                                        .translate(
                                          'inspection_tree.selected_points_status',
                                        )
                                        .replaceFirst(
                                          '{selected}',
                                          '${selectedPointUids.length}',
                                        )
                                        .replaceFirst(
                                          '{total}',
                                          '${selectedRecord!.points!.length}',
                                        ),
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
                  child: Text(_lang.translate('cancel')),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _confirm,
                  icon: const Icon(Icons.check),
                  label: Text(_lang.translate('confirm')),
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
