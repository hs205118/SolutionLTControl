// ...existing code...
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../config/download_config_provider.dart';
import '../../../config/download_language_provider.dart';
import 'dart:typed_data';

class DataInspectionDetailPage extends StatefulWidget {
  final DataInspectionRecordEntity record;
  final VoidCallback onDelete;
  final VoidCallback onExport;
  final Future<bool> Function(String) onPacketDelete;

  const DataInspectionDetailPage({
    super.key,
    required this.record,
    required this.onDelete,
    required this.onExport,
    required this.onPacketDelete,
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
            icon: const Icon(Icons.download),
            onPressed: widget.onExport,
            tooltip: lang.translate('report.export'),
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
                      child: Text(lang.translate('cancel')),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(true),
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: Text(lang.translate('confirm')),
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
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ExpansionTile(
                      initiallyExpanded: true,
                      leading: CircleAvatar(
                        backgroundColor:
                            Theme.of(context).primaryColor.withOpacity(0.1),
                        child: Icon(
                          Icons.location_on,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                      title: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  point.pointName ??
                                      lang.translate(
                                          'data_inspection.unnamed_point'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .primaryColor
                                      .withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${point.packets?.length ?? 0} ${lang.translate('common.items_suffix')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).primaryColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            downloadConfigProvider.getDeviceName(
                              point.mtCode,
                              point.mtName,
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                      subtitle:
                          point.pointMark != null && point.pointMark!.isNotEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    point.pointMark!,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                )
                              : null,
                      children: [
                        if (point.packets != null && point.packets!.isNotEmpty)
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: point.packets!.length,
                            itemBuilder: (context, packetIndex) {
                              final packet = point.packets![packetIndex];
                              return ListTile(
                                dense: true,
                                leading: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.blue.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${packetIndex + 1}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blue,
                                      ),
                                    ),
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Text(
                                      '${packet.value ?? ''}',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      downloadConfigProvider.getUniteName(
                                        point.mtCode,
                                        point.uniteCode,
                                        point.uniteName,
                                      ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  packet.createTime
                                          ?.toString()
                                          .substring(0, 19) ??
                                      '',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: IconButton(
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
                                              'report.confirm_delete'),
                                        ),
                                        content: Text(
                                          lang.translate(
                                            'data_collection.confirm_delete_packet',
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(dialogCtx)
                                                    .pop(false),
                                            child:
                                                Text(lang.translate('cancel')),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(dialogCtx)
                                                    .pop(true),
                                            style: TextButton.styleFrom(
                                              foregroundColor: Colors.red,
                                            ),
                                            child:
                                                Text(lang.translate('confirm')),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (confirmed != true) return;

                                    final ok =
                                        await widget.onPacketDelete(packet.uid);
                                    if (ok) {
                                      setState(() {
                                        point.packets?.removeWhere(
                                            (p) => p.uid == packet.uid);
                                      });
                                    }
                                  },
                                ),
                              );
                            },
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: Text(
                                lang.translate(
                                  'data_collection.no_measurement_data',
                                ),
                                style: TextStyle(color: Colors.grey[600]),
                              ),
                            ),
                          ),
                      ],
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

  Widget _buildBasicInfoCard(
      BuildContext context, DownloadLanguageProvider lang) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.translate('data_inspection.basic_info'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Divider(),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildInfoRow(
                        context,
                        Icons.assignment,
                        lang.translate('data_inspection.name'),
                        _record.inspecetionName ??
                            lang.translate(
                                'data_inspection.unnamed_inspection'),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoRow(
                        context,
                        Icons.person,
                        lang.translate('data_inspection.inspector'),
                        _record.inspecetionPerson ??
                            lang.translate('common.none'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildInfoRow(
                        context,
                        Icons.access_time,
                        lang.translate('data_inspection.inspection_time'),
                        _record.inspectionTime?.toString().substring(0, 19) ??
                            lang.translate('common.none'),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoRow(
                        context,
                        Icons.location_on,
                        lang.translate('data_inspection.address'),
                        _record.location ?? lang.translate('common.none'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_record.inspecetionMark != null &&
                _record.inspecetionMark!.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildInfoRow(
                context,
                Icons.note,
                lang.translate('data_inspection.remark'),
                _record.inspecetionMark!,
              ),
            ],
          ],
        ),
      ),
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
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  _record.photo!,
                  width: double.infinity,
                  height: 200,
                  fit: BoxFit.cover,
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

  Widget _buildInfoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Theme.of(context).primaryColor),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
// ...existing code...
