import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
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

class _DataCollectionWidgetState extends BaseDataQueryState<
    DataCollectionRecordEntity, DataCollectionWidget> {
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
    return await _database.getDataCollectionRecordsCount(
        userCode: userCode, startTime: startTime, endTime: endTime);
  }

  @override
  Future<List<DataCollectionRecordEntity>> queryRecordsPaginated({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) async {
    // 仅查询记录基本信息（不带 packets）
    final results = await _database.queryDataCollectionRecordsBasic(
      userCode: userCode,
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
    final userCode = context.read<UserProvider>().userCode;
    await _database.deleteDataCollectionRecords(uids, userCode: userCode);
  }

  @override
  Future<void> deletePacket(String packetUid) async {
    final userCode = context.read<UserProvider>().userCode;
    await _database
        .deleteDataCollectionPackets([packetUid], userCode: userCode);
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
      TextCellValue(lang.translate('data_collection.header.value')),
      TextCellValue(lang.translate('data_collection.header.measure_time')),
    ];
  }

  @override
  List<List<CellValue>> getExcelRowsForItem(DataCollectionRecordEntity item,
      DownloadConfigProvider downloadConfigProvider) {
    final rows = <List<CellValue>>[];

    if (item.packets != null && item.packets!.isNotEmpty) {
      for (var packet in item.packets!) {
        rows.add([
          TextCellValue(
              downloadConfigProvider.getDeviceName(item.mtCode, item.mtName)),
          TextCellValue(downloadConfigProvider.getUniteName(
              item.mtCode, item.uniteCode, item.uniteName)),
          TextCellValue(item.createDateTime?.toString().substring(0, 19) ?? ''),
          TextCellValue(item.subDataCount.toString()),
          TextCellValue(packet.value?.toString() ?? ''),
          TextCellValue(
              packet.createDateTime?.toString().substring(0, 19) ?? ''),
        ]);
      }
    } else {
      rows.add([
        TextCellValue(
            downloadConfigProvider.getDeviceName(item.mtCode, item.mtName)),
        TextCellValue(downloadConfigProvider.getUniteName(
            item.mtCode, item.uniteCode, item.uniteName)),
        TextCellValue(item.createDateTime?.toString().substring(0, 19) ?? ''),
        TextCellValue(item.subDataCount.toString()),
        TextCellValue(''),
        TextCellValue(''),
      ]);
    }

    return rows;
  }

  Future<void> _loadPacketsForRecord(DataCollectionRecordEntity item) async {
    // 如果已经在加载中则直接返回
    if (_loadingRecordIds.contains(item.uid)) return;

    // 非强制刷新时：只有当未标记为已加载或 item.packets 为空/未加载时才去加载
    final hasPackets = item.packets != null && item.packets!.isNotEmpty;
    if (_loadedRecordIds.contains(item.uid) && hasPackets) {
      return;
    }

    setState(() {
      _loadingRecordIds.add(item.uid);
      _loadErrors.remove(item.uid);
    });

    try {
      final packets = await _database.getDataCollectionPacketsById(item.uid);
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
      DataCollectionRecordEntity item) async {
    // 先确保已加载 packets
    await _loadPacketsForRecord(item);

    if (!mounted) return;

    // 跳转到详情页
    await Navigator.push(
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
          onExport: () => exportToExcel(downloadConfigProvider, items: [item]),
          onPacketDelete: (packetUid) async {
            try {
              // 删除数据库记录
              await deletePacket(packetUid);

              // 直接在当前 item 上更新 UI
              if (mounted) {
                setState(() {
                  // 移除对应的 packet
                  item.packets?.removeWhere((p) => p.uid == packetUid);

                  // 同步 subDataCount
                  if (item.subDataCount > 0) {
                    item.subDataCount = item.subDataCount - 1;
                  }

                  // 同步已加载标记
                  if (item.packets == null || item.packets!.isEmpty) {
                    _loadedRecordIds.remove(item.uid);
                  } else {
                    _loadedRecordIds.add(item.uid);
                  }
                });
              }

              if (context.mounted) {
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(
                        context
                            .read<DownloadLanguageProvider>()
                            .translate('report.delete_success'),
                      ),
                      duration: const Duration(seconds: 1)),
                );
              }
              return true;
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(
                          '${context.read<DownloadLanguageProvider>().translate('report.delete_failed_prefix')}: $e'),
                      duration: const Duration(seconds: 2)),
                );
              }
              return false;
            }
          },
        ),
      ),
    );

    // 返回后刷新当前页面以确保数据一致（如果 item 仍在列表中）
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget buildListItem(
    BuildContext context,
    DataCollectionRecordEntity item,
    bool isSelected,
  ) {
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
        title: Row(
          children: [
            Expanded(
              child: Text(
                downloadConfigProvider.getDeviceName(item.mtCode, item.mtName),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (value) {
                switch (value) {
                  case 'view':
                    navigateToDetailPage(downloadConfigProvider, item);
                    break;
                  case 'export':
                    exportToExcel(downloadConfigProvider, items: [item]);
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
                    item.createDateTime?.toString().substring(0, 19) ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.category, size: 14),
                  const SizedBox(width: 4),
                  Text(
                      downloadConfigProvider.getUniteName(
                          item.mtCode, item.uniteCode, item.uniteName),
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
            ],
          ),
        ),
        onExpansionChanged: (expanded) async {
          if (expanded) {
            // 展开时按需加载该记录的明细
            await _loadPacketsForRecord(item);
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
                    onPressed: () => _loadPacketsForRecord(item),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(lang.translate('report.retry')),
                  ),
                ],
              ),
            )
          else
            ...((item.packets ?? const [])
                .map(
                  (packet) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.data_usage, size: 20),
                    title: Text('${packet.value ?? ''}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          packet.createDateTime?.toString().substring(11, 19) ??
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
                                    lang.translate('report.confirm_delete')),
                                content: Text(lang.translate(
                                    'data_collection.confirm_delete_packet')),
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
                                        foregroundColor: Colors.red),
                                    child: Text(lang.translate('confirm')),
                                  ),
                                ],
                              ),
                            );

                            if (confirmed != true) return;

                            final packetUid =
                                packet.uid; // capture before await
                            try {
                              await deletePacket(packetUid);

                              if (!mounted) return;
                              setState(() {
                                // 从当前 item 移除对应 packet，保持 ExpansionTile 展开状态
                                item.packets
                                    ?.removeWhere((p) => p.uid == packetUid);

                                // 同步 subDataCount（若存在）
                                try {
                                  if (item.subDataCount > 0) {
                                    item.subDataCount = item.subDataCount - 1;
                                  }
                                } catch (_) {}

                                // 同步已加载标记
                                if (item.packets == null ||
                                    item.packets!.isEmpty) {
                                  _loadedRecordIds.remove(item.uid);
                                } else {
                                  _loadedRecordIds.add(item.uid);
                                }
                              });

                              ScaffoldMessenger.of(context).clearSnackBars();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text(lang
                                        .translate('report.delete_success')),
                                    duration: const Duration(seconds: 1)),
                              );
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).clearSnackBars();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      '${lang.translate('report.delete_failed_prefix')}: $e'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                )
                .toList()),
        ],
      ),
    );
  }
}
