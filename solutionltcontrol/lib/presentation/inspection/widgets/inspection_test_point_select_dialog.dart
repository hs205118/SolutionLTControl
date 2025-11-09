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
  final Future<List<DataInspectionPointEntity>?> Function(String recordId)
      fetchPoints;
  final DownloadLanguageProvider lang;

  const InspectionTreeDialog({
    super.key,
    required this.records,
    required this.fetchPoints,
    required this.lang,
  });

  @override
  State<InspectionTreeDialog> createState() => _InspectionTreeDialogState();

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
          Navigator.of(context, rootNavigator: true).pop();
        }
      } catch (_) {
      } finally {
        loadingDialogContext = null;
        loadingShown = false;
        await Future.delayed(const Duration(milliseconds: 10));
      }
    }

    try {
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

      final records = await fetchRecords();
      await closeLoading();

      if (records == null || records.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(lang.translate('inspection_tree.no_records')),
            ),
          );
        }
        return null;
      }

      if (context.mounted) {
        return await Navigator.of(context).push<InspectionSelectionResult>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (context) => InspectionTreeDialog(
              records: records,
              fetchPoints: fetchPointsForRecord,
              lang: lang,
            ),
          ),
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

class _InspectionTreeDialogState extends State<InspectionTreeDialog>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  late TabController _tabController;

  DataInspectionRecordEntity? selectedRecord;
  Set<String> selectedPointUids = {};
  String? errorMessage;
  String _searchQuery = '';

  List<DataInspectionPointEntity> _currentPoints = [];
  bool _isLoadingPoints = false;
  String? _pointsErrorMessage;

  DownloadLanguageProvider get _lang => widget.lang;

  List<DataInspectionRecordEntity> get _filteredRecords {
    if (_searchQuery.isEmpty) {
      return widget.records;
    }
    return widget.records.where((record) {
      final name = record.inspecetionName?.toLowerCase() ?? '';
      final person = record.inspecetionPerson?.toLowerCase() ?? '';
      final location = record.location?.toLowerCase() ?? '';
      final query = _searchQuery.toLowerCase();
      return name.contains(query) ||
          person.contains(query) ||
          location.contains(query);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: 0);

    // 添加监听器确保索引始终有效
    _tabController.addListener(() {
      if (_tabController.index >= _tabController.length) {
        // 如果索引超出范围，重置为0
        if (mounted && !_tabController.indexIsChanging) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _tabController.index >= _tabController.length) {
              _tabController.index = 0;
            }
          });
        }
      }
    });

    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });

    // 默认选中第一个记录
    if (widget.records.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _selectRecord(widget.records.first);
        }
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _selectRecord(DataInspectionRecordEntity record) async {
    if (selectedRecord?.uid == record.uid) return;

    setState(() {
      selectedRecord = record;
      _isLoadingPoints = true;
      _pointsErrorMessage = null;
      _currentPoints.clear();
      selectedPointUids.clear();
      errorMessage = null;
    });

    try {
      final points = await widget.fetchPoints(record.uid);
      if (mounted) {
        setState(() {
          _currentPoints = points ?? [];
          // 默认全选
          for (var point in _currentPoints) {
            if (point.uid.isNotEmpty) {
              selectedPointUids.add(point.uid);
            }
          }
        });
        // 自动切换到巡检点标签页（带边界检查和延迟执行）
        if (mounted && _tabController.length == 2) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                !_tabController.indexIsChanging &&
                _tabController.index != 1 &&
                1 < _tabController.length) {
              try {
                _tabController.animateTo(1);
              } catch (e) {
                // 忽略动画错误
                debugPrint('Tab animation error: $e');
              }
            }
          });
        }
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
          _isLoadingPoints = false;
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
        for (var point in _currentPoints) {
          if (point.uid.isNotEmpty) {
            selectedPointUids.add(point.uid);
          }
        }
      } else {
        selectedPointUids.clear();
      }
    });
  }

  void _confirm() {
    if (selectedRecord == null) {
      setState(() {
        errorMessage = _lang.translate('inspection_tree.please_select_record');
      });
      if (mounted && _tabController.length == 2) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !_tabController.indexIsChanging &&
              0 < _tabController.length) {
            try {
              _tabController.animateTo(0);
            } catch (e) {
              debugPrint('Tab animation error: $e');
            }
          }
        });
      }
      return;
    }

    if (selectedPointUids.isEmpty) {
      setState(() {
        errorMessage = _lang.translate('inspection_tree.please_select_point');
      });
      if (mounted && _tabController.length == 2) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !_tabController.indexIsChanging &&
              1 < _tabController.length) {
            try {
              _tabController.animateTo(1);
            } catch (e) {
              debugPrint('Tab animation error: $e');
            }
          }
        });
      }
      return;
    }
    List<String> pointNames = [];
    for (var point in _currentPoints) {
      if (point.uid.isNotEmpty && selectedPointUids.contains(point.uid)) {
        pointNames.add(
          point.pointName ?? _lang.translate('data_inspection.unnamed_point'),
        );
      }
    }

    final result = InspectionSelectionResult(
      recordUid: selectedRecord!.uid,
      recordName: selectedRecord!.inspecetionName ??
          _lang.translate('inspection_tree.unnamed_record'),
      pointUids: selectedPointUids.toList(),
      pointNames: pointNames,
    );

    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: _lang.translate('cancel'),
        ),
        title: Row(
          children: [
            Icon(Icons.assignment,
                size: 24, color: Theme.of(context).primaryColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _lang.translate('inspection_tree.select_record_title'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // 搜索框
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) {
                // 完成输入时收起键盘
                FocusScope.of(context).unfocus();
              },
              decoration: InputDecoration(
                hintText: _lang.translate('inspection_tree.search_hint'),
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          _searchController.clear();
                          FocusScope.of(context).unfocus();
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                isDense: true,
              ),
            ),
          ),
          // 错误提示
          if (errorMessage != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning, color: Colors.red, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: const TextStyle(color: Colors.red, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),

          // 选中记录信息卡片
          if (selectedRecord != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor.withOpacity(0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).primaryColor.withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle,
                      color: Theme.of(context).primaryColor, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selectedRecord!.inspecetionName ??
                              _lang.translate('inspection_tree.unnamed_record'),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_lang.translate('inspection_tree.selected_points')}: ${selectedPointUids.length}/${_currentPoints.length}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 确认按钮
                  ElevatedButton.icon(
                    onPressed: _confirm,
                    icon: const Icon(Icons.check, size: 16),
                    label: Text(_lang.translate('confirm')),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ),

          // TabBar
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius: BorderRadius.circular(8),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: Theme.of(context).primaryColor,
                borderRadius: BorderRadius.circular(8),
              ),
              labelColor: Colors.white,
              unselectedLabelColor: Colors.grey[700],
              labelStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
              tabs: [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.list_alt, size: 18),
                      const SizedBox(width: 6),
                      Text(_lang.translate('inspection_tree.records_tab')),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.place, size: 18),
                      const SizedBox(width: 6),
                      Text(_lang.translate('inspection_tree.points_tab')),
                      if (_currentPoints.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        AnimatedBuilder(
                          animation: _tabController,
                          builder: (context, child) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: _tabController.index == 1
                                    ? Colors.white24
                                    : Theme.of(context).primaryColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${selectedPointUids.length}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // TabBarView
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildRecordsList(),
                _buildPointsList(),
              ],
            ),
          ),

          // 底部按钮
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(_lang.translate('cancel')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _confirm,
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(_lang.translate('confirm')),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordsList() {
    final filteredRecords = _filteredRecords;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: filteredRecords.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search_off, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 12),
                  Text(
                    _lang.translate('inspection_tree.no_search_results'),
                    style: TextStyle(color: Colors.grey[600], fontSize: 14),
                  ),
                ],
              ),
            )
          : ListView.separated(
              itemCount: filteredRecords.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final record = filteredRecords[index];
                final isSelected = selectedRecord?.uid == record.uid;

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  elevation: isSelected ? 3 : 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : Colors.grey[300]!,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    onTap: () => _selectRecord(record),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  record.inspecetionName ??
                                      _lang.translate(
                                          'inspection_tree.unnamed_record'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: isSelected
                                        ? Theme.of(context).primaryColor
                                        : null,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isSelected)
                                Icon(
                                  Icons.check_circle,
                                  color: Theme.of(context).primaryColor,
                                  size: 22,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _buildInfoRow(
                            Icons.person,
                            record.inspecetionPerson ??
                                _lang.translate('common.none'),
                          ),
                          const SizedBox(height: 4),
                          _buildInfoRow(
                            Icons.access_time,
                            record.inspectionTime
                                    ?.toString()
                                    .substring(0, 16) ??
                                _lang.translate('common.none'),
                          ),
                          if (record.location != null &&
                              record.location!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            _buildInfoRow(
                              Icons.location_on,
                              record.location!,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildInfoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Colors.grey[600]),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildPointsList() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          // 全选/取消全选按钮
          if (_currentPoints.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _toggleAllPoints(true),
                      icon: const Icon(Icons.check_box, size: 18),
                      label: Text(_lang.translate('common.select_all')),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _toggleAllPoints(false),
                      icon: const Icon(Icons.check_box_outline_blank, size: 18),
                      label: Text(_lang.translate('common.deselect_all')),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 列表内容
          Expanded(child: _buildPointsContent()),
        ],
      ),
    );
  }

  Widget _buildPointsContent() {
    if (_isLoadingPoints) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pointsErrorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                _pointsErrorMessage!,
                style: const TextStyle(color: Colors.red, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      );
    }

    if (selectedRecord == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_back, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              _lang.translate('inspection_tree.select_record_first'),
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
          ],
        ),
      );
    }

    if (_currentPoints.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_off, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              _lang.translate('inspection_tree.no_points_for_record'),
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: _currentPoints.length,
      itemBuilder: (context, index) {
        final point = _currentPoints[index];
        final isSelected =
            point.uid.isNotEmpty && selectedPointUids.contains(point.uid);

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          elevation: isSelected ? 2 : 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: isSelected
                  ? Theme.of(context).primaryColor
                  : Colors.grey[300]!,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: point.uid.isNotEmpty ? () => _togglePoint(point.uid) : null,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  // 序号圆圈
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : Colors.grey[300],
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${point.pointOrder ?? index + 1}',
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.grey[700],
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 内容
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          point.pointName ??
                              _lang.translate('data_inspection.unnamed_point'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                isSelected ? FontWeight.bold : FontWeight.w500,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (point.pointMark != null &&
                            point.pointMark!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            point.pointMark!,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  // 复选框
                  Checkbox(
                    value: isSelected,
                    onChanged: point.uid.isNotEmpty
                        ? (_) => _togglePoint(point.uid)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
