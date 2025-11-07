import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';
import '../../../config/download_language_provider.dart';

class DataInspectionDetailPage extends StatelessWidget {
  final DataInspectionRecordEntity record;
  final VoidCallback onDelete;
  final VoidCallback onExport;
  final Function(String) onPacketDelete;

  const DataInspectionDetailPage({
    super.key,
    required this.record,
    required this.onDelete,
    required this.onExport,
    required this.onPacketDelete,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('data_inspection.detail_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: onExport,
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
                onDelete();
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
            // 基本信息卡片
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lang.translate('data_inspection.basic_info'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Divider(),
                    _buildInfoRow(
                      context,
                      Icons.assignment,
                      lang.translate('data_inspection.name'),
                      record.inspecetionName ??
                          lang.translate('data_inspection.unnamed_inspection'),
                    ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                      context,
                      Icons.access_time,
                      lang.translate('data_inspection.inspection_time'),
                      record.inspectionTime?.toString().substring(0, 19) ??
                          lang.translate('common.none'),
                    ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                      context,
                      Icons.person,
                      lang.translate('data_inspection.inspector'),
                      record.inspecetionPerson ?? lang.translate('common.none'),
                    ),
                    if (record.inspecetionMark != null &&
                        record.inspecetionMark!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildInfoRow(
                        context,
                        Icons.note,
                        lang.translate('data_inspection.remark'),
                        record.inspecetionMark!,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // 测试点列表
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                lang
                    .translate('data_inspection.points_with_count')
                    .replaceFirst('{count}', '${record.points?.length ?? 0}'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),

            if (record.points != null && record.points!.isNotEmpty)
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: record.points!.length,
                itemBuilder: (context, pointIndex) {
                  final point = record.points![pointIndex];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ExpansionTile(
                      initiallyExpanded: true,
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(
                          context,
                        ).primaryColor.withValues(alpha: 0.1),
                        child: Icon(
                          Icons.location_on,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                      title: Text(
                        point.pointName ??
                            lang.translate('data_inspection.unnamed_point'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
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
                                    color: Colors.blue.withValues(alpha: 0.1),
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
                                title: const Text(
                                  '后期再添加XXXX2222',
                                  //packet.mtName ??
                                  //    lang.translate(
                                  //      'data_collection.unknown_measurement_item',
                                  //    ),
                                  style: TextStyle(fontSize: 14),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        const Icon(Icons.straighten, size: 12),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${packet.value ?? ''}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        const Icon(Icons.schedule, size: 12),
                                        const SizedBox(width: 4),
                                        Text(
                                          packet.createTime
                                                  ?.toString()
                                                  .substring(0, 19) ??
                                              '',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ],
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
                                            'report.confirm_delete',
                                          ),
                                        ),
                                        content: Text(
                                          lang.translate(
                                            'data_collection.confirm_delete_packet',
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.of(
                                              dialogCtx,
                                            ).pop(false),
                                            child: Text(
                                              lang.translate('cancel'),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () => Navigator.of(
                                              dialogCtx,
                                            ).pop(true),
                                            style: TextButton.styleFrom(
                                              foregroundColor: Colors.red,
                                            ),
                                            child: Text(
                                              lang.translate('confirm'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (confirmed == true) {
                                      onPacketDelete(packet.uid);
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
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 48,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        lang.translate('data_inspection.no_points'),
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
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
        Icon(icon, size: 20, color: Theme.of(context).primaryColor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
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
