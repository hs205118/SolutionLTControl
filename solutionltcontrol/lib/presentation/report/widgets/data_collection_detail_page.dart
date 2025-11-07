import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import '../../../../data/entity/data_collection_record_entity.dart';

class DataCollectionDetailPage extends StatelessWidget {
  final DataCollectionRecordEntity record;
  final VoidCallback onDelete;
  final VoidCallback onExport;
  final Function(String) onPacketDelete;

  const DataCollectionDetailPage({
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
        title: Text(lang.translate('data_collection.detail_title')),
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
                      lang.translate('data_collection.basic_info'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Divider(),
                    _buildInfoRow(context, Icons.devices,
                        lang.translate('data_collection.device_name'), "待完善AVC"
                        //record.deviceName,
                        ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                        context,
                        Icons.category,
                        lang.translate('data_collection.material_name'),
                        "待完善AVC33"
                        //record.materialName,
                        ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                      context,
                      Icons.access_time,
                      lang.translate('data_collection.created_at'),
                      record.createTime?.toString().substring(0, 19) ??
                          lang.translate('common.none'),
                    ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                        context,
                        Icons.data_usage,
                        lang.translate('data_collection.sub_data_count'),
                        "待完善AVCFFFF"
                        //'${record.subDataCount} ${lang.translate('common.items_suffix')}',
                        ),
                  ],
                ),
              ),
            ),

            // 测量数据列表
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                lang
                    .translate('data_collection.measurement_data_with_count')
                    .replaceFirst('{count}', '${record.packets?.length ?? 0}'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),

            if (record.packets != null && record.packets!.isNotEmpty)
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: record.packets!.length,
                itemBuilder: (context, index) {
                  final packet = record.packets![index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(
                          context,
                        ).primaryColor.withValues(alpha: 0.1),
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: Theme.of(context).primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Text(
                        "待完善333333AVC",
                        //packet.mtName ??
                        //     lang.translate(
                        ////      'data_collection.unknown_measurement_item',
                        //    ),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.straighten, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                "待完善AV5555555C",
                                // '${packet.uniteName ?? ''}: ${packet.value ?? ''}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.schedule, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                packet.createTime?.toString().substring(
                                          0,
                                          19,
                                        ) ??
                                    '',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ],
                      ),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogCtx) => AlertDialog(
                              title: Text(
                                lang.translate('report.confirm_delete'),
                              ),
                              content: Text(
                                lang.translate(
                                  'data_collection.confirm_delete_packet',
                                ),
                              ),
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
                                    foregroundColor: Colors.red,
                                  ),
                                  child: Text(lang.translate('confirm')),
                                ),
                              ],
                            ),
                          );

                          if (confirmed == true) {
                            onPacketDelete(packet.uid);
                          }
                        },
                      ),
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
                        lang.translate('data_collection.no_measurement_data'),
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
