// ...existing code...
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../config/download_config_provider.dart';
import '../../../config/download_language_provider.dart';
import '../../inspection/widgets/inspection_history_table.dart';
import 'dart:typed_data';

class DataInspectionDetailPage extends StatefulWidget {
  final DataInspectionRecordEntity record;
  final VoidCallback onDelete;
  final VoidCallback onExport;
  final VoidCallback onShare;
  final Future<bool> Function(String)? onPacketDelete;

  const DataInspectionDetailPage({
    super.key,
    required this.record,
    required this.onDelete,
    required this.onExport,
    required this.onShare,
    this.onPacketDelete,
  });

  @override
  State<DataInspectionDetailPage> createState() =>
      _DataInspectionDetailPageState();
}

class _DataInspectionDetailPageState extends State<DataInspectionDetailPage> {
  late DataInspectionRecordEntity _record;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final downloadConfigProvider = context.read<DownloadConfigProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('data_inspection.detail_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: widget.onShare,
            tooltip: lang.translate('common.share'),
          ),
          IconButton(
            icon: const Icon(Icons.save_alt),
            onPressed: widget.onExport,
            tooltip: lang.translate('common.save'),
          ),
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogCtx) => AlertDialog(
                  title: Text(lang.translate('report.confirm_delete')),
                  content: Text(lang.translate('report.confirm_delete_single')),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(false),
                      child: Text(lang.translate('common.cancel')),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(true),
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: Text(lang.translate('common.confirm')),
                    ),
                  ],
                ),
              );

              if (confirmed == true) {
                widget.onDelete();
              }
            },
            tooltip: lang.translate('report.delete'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 基本信息卡片（两列布局）
            _buildBasicInfoCard(context, lang),

            // 照片展示区域
            if (_record.photo != null && _record.photo!.isNotEmpty)
              _buildPhotosSection(context, lang),

            // 测试点列表
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                lang
                    .translate('data_inspection.points_with_count')
                    .replaceFirst('{count}', '${_record.points?.length ?? 0}'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),

            if (_record.points != null && _record.points!.isNotEmpty)
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _record.points!.length,
                itemBuilder: (context, pointIndex) {
                  final point = _record.points![pointIndex];
                  // 修改时间：2026-07-12  修改原因：报告详情页同步取消
                  // 测试点外层折叠卡片，使测试点、设备名称和数据表格组成
                  // 一个可折叠区域，与报告列表及巡检采集页保持一致。
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: InspectionHistoryTable(
                      key: ValueKey(point.uid),
                      initiallyExpanded: true,
                      pointName: point.pointName ??
                          lang.translate('data_inspection.unnamed_point'),
                      deviceName: downloadConfigProvider.getDeviceName(
                        point.mtCode,
                        point.mtName,
                      ),
                      rows: (point.packets ?? const [])
                          .map(
                            (packet) => InspectionHistoryRow(
                              id: packet.uid,
                              timestamp: packet.createDateTime,
                              value: '${packet.value ?? ''}',
                            ),
                          )
                          .toList(),
                      unit: downloadConfigProvider.getUniteName(
                        point.mtCode,
                        point.uniteCode,
                        point.uniteName,
                      ),
                      material: downloadConfigProvider.getMaterialName(
                        point.mtCode,
                        point.uniteCode,
                        '',
                      ),
                      onDelete: widget.onPacketDelete == null
                          ? null
                          : (row) async {
                              final confirmed =
                                  await _confirmPacketDelete(lang);
                              if (!confirmed) return;
                              final ok = await widget.onPacketDelete!(row.id);
                              if (ok && mounted) {
                                setState(() {
                                  point.packets?.removeWhere(
                                      (packet) => packet.uid == row.id);
                                });
                              }
                            },
                    ),
                  );
                },
              )
            else
              _buildEmpty(lang),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmPacketDelete(DownloadLanguageProvider lang) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(lang.translate('report.confirm_delete')),
        content: Text(
          lang.translate('data_collection.confirm_delete_packet'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(lang.translate('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(lang.translate('common.confirm')),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Widget _buildBasicInfoCard(
      BuildContext context, DownloadLanguageProvider lang) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.translate('data_inspection.basic_info'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 12),
            _buildInfoRowHorizontal(
              context,
              Icons.assignment,
              lang.translate('data_inspection.name'),
              _record.inspectionName ??
                  lang.translate('data_inspection.unnamed_inspection'),
            ),
            const SizedBox(height: 12),
            _buildInfoRowHorizontal(
              context,
              Icons.person,
              lang.translate('data_inspection.inspector'),
              _record.inspectionPerson ?? lang.translate('common.none'),
            ),
            const SizedBox(height: 12),
            _buildInfoRowHorizontal(
              context,
              Icons.access_time,
              lang.translate('data_inspection.inspection_time'),
              _record.inspectionTime?.toString().substring(0, 19) ??
                  lang.translate('common.none'),
            ),
            const SizedBox(height: 12),
            _buildInfoRowHorizontal(
              context,
              Icons.location_on,
              lang.translate('data_inspection.address'),
              _record.location ?? lang.translate('common.none'),
              isLongText: true,
            ),
            if (_record.inspectionMark != null &&
                _record.inspectionMark!.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildInfoRowHorizontal(
                context,
                Icons.note,
                lang.translate('data_inspection.remark'),
                _record.inspectionMark!,
                isLongText: true,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRowHorizontal(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    bool isLongText = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 图标
        Icon(icon, size: 20, color: Theme.of(context).primaryColor),
        const SizedBox(width: 8),
        // 标签
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[700],
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        // 内容
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
            maxLines: isLongText ? 3 : 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  // ...existing code...
  Widget _buildPhotosSection(
      BuildContext context, DownloadLanguageProvider lang) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.translate('data_inspection.photos'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _showFullImage(context, _record.photo!),
              child: Container(
                width: double.infinity,
                height: 240,
                color: Colors.black12,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    _record.photo!,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
// ...existing code...

  void _showFullImage(BuildContext context, Uint8List imageBytes) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(
          child: Image.memory(imageBytes),
        ),
      ),
    );
  }

  Widget _buildEmpty(DownloadLanguageProvider lang) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.inbox_outlined, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 8),
            Text(
              lang.translate('data_inspection.no_points'),
              style: TextStyle(color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }
}
// ...existing code...
