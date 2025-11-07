import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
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
    final downloadConfigProvider = context.read<DownloadConfigProvider>();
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
            // 基本信息卡片：两列布局，节省垂直空间
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lang.translate('data_collection.basic_info'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    const Divider(),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildInfoRow(
                            context,
                            Icons.devices,
                            lang.translate('data_collection.device_name'),
                            downloadConfigProvider.getDeviceName(
                                record.mtCode, record.mtName),
                          ),
                          const SizedBox(height: 8),
                          _buildInfoRow(
                            context,
                            Icons.category,
                            lang.translate('data_collection.material_name'),
                            downloadConfigProvider.getUniteName(record.mtCode,
                                record.uniteCode, record.uniteName),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          _buildInfoRow(
                            context,
                            Icons.access_time,
                            lang.translate('data_collection.created_at'),
                            record.createTime?.toString().substring(0, 19) ??
                                lang.translate('common.none'),
                          ),
                          const SizedBox(height: 8),
                          _buildInfoRow(
                            context,
                            Icons.data_usage,
                            lang.translate('data_collection.sub_data_count'),
                            '${record.subDataCount} ${lang.translate('common.items_suffix')}',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 测量数据标题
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

            // 测量数据列表：每项一行显示 值 和 时间（右侧）
            if (record.packets != null && record.packets!.isNotEmpty)
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: record.packets!.length,
                itemBuilder: (context, index) {
                  final packet = record.packets![index];
                  final timeStr =
                      packet.createTime?.toString().substring(0, 19) ?? '';
                  final valueStr = packet.value?.toString() ?? '';
                  final unitName = downloadConfigProvider.getUniteName(
                      record.mtCode, record.uniteCode, record.uniteName);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            Theme.of(context).primaryColor.withOpacity(0.08),
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: Theme.of(context).primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Text(
                        valueStr,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      // 一行显示： 左侧为值（可省略），右侧为时间
                      subtitle: Row(
                        children: [
                          Expanded(
                            child: Text(
                              unitName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            timeStr,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey),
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
                              title:
                                  Text(lang.translate('report.confirm_delete')),
                              content: Text(
                                lang.translate(
                                    'data_collection.confirm_delete_packet'),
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
