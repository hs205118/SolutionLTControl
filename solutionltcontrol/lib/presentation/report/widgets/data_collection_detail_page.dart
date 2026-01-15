// ...existing code...
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import '../../../../data/entity/data_collection_record_entity.dart';

class DataCollectionDetailPage extends StatefulWidget {
  final DataCollectionRecordEntity record;
  final Future<bool> Function(String) onPacketDelete;
  final Future<void> Function() onDelete;
  final VoidCallback onExport;
  final VoidCallback onShare;

  const DataCollectionDetailPage({
    super.key,
    required this.record,
    required this.onPacketDelete,
    required this.onDelete,
    required this.onExport,
    required this.onShare,
  });

  @override
  State<DataCollectionDetailPage> createState() =>
      _DataCollectionDetailPageState();
}

class _DataCollectionDetailPageState extends State<DataCollectionDetailPage> {
  late DataCollectionRecordEntity _record; // 本地引用 (同一个对象，也可直接用 widget.record)

  @override
  void initState() {
    super.initState();
    _record = widget.record;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final downloadConfigProvider = context.read<DownloadConfigProvider>();

    // 获取基本信息显示的单位名称（优先取第一个数据包的单位）
    String strMaterialName = '';
    if (_record.packets != null && _record.packets!.isNotEmpty) {
      final firstPacket = _record.packets!.first;
      strMaterialName = downloadConfigProvider.getMaterialName(
          _record.mtCode, firstPacket.uniteCode, firstPacket.uniteName);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('data_collection.detail_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: lang.translate('share'),
            onPressed: widget.onShare,
          ),
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: widget.onExport,
            tooltip: lang.translate('report.export'),
          ),
          IconButton(
            icon: const Icon(Icons.delete),
            tooltip: lang.translate('report.delete'),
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
                await widget.onDelete();
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBasicInfoCard(
                context, lang, downloadConfigProvider, strMaterialName),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                lang
                    .translate('data_collection.measurement_data_with_count')
                    .replaceFirst('{count}', '${_record.packets?.length ?? 0}'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            if (_record.packets != null && _record.packets!.isNotEmpty)
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _record.packets!.length,
                itemBuilder: (context, index) {
                  final packet = _record.packets![index];
                  final packetUnitName = downloadConfigProvider.getUniteName(
                      _record.mtCode, packet.uniteCode, packet.uniteName);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            Theme.of(context).primaryColor.withOpacity(0.1),
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: Theme.of(context).primaryColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Text(
                        packet.value?.toString() ?? "",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Row(
                        children: [
                          Expanded(
                            child: Text(
                              packetUnitName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            packet.createDateTime
                                    ?.toString()
                                    .substring(0, 19) ??
                                '',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                      trailing: IconButton(
                        icon:
                            const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogCtx) => AlertDialog(
                              title:
                                  Text(lang.translate('report.confirm_delete')),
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

                          final ok = await widget.onPacketDelete(packet.uid);
                          if (ok) {
                            //删除成功，触发重绘
                            setState(() {});
                          }
                        },
                      ),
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
    BuildContext context,
    DownloadLanguageProvider lang,
    DownloadConfigProvider cfg,
    String strMaterialName,
  ) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题在最上面
            Text(
              lang.translate('data_collection.basic_info'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Divider(),
            const SizedBox(height: 6),
            // 下方两列信息
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildInfoRow(
                        context,
                        Icons.devices,
                        lang.translate('data_collection.device_name'),
                        cfg.getDeviceName(_record.mtCode, _record.mtName),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoRow(
                        context,
                        Icons.category,
                        lang.translate('data_collection.material_name'),
                        strMaterialName, // 保持你当前的显示内容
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
                        lang.translate('data_collection.created_at'),
                        _record.createDateTime?.toString().substring(0, 19) ??
                            lang.translate('common.none'),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoRow(
                        context,
                        Icons.data_usage,
                        lang.translate('data_collection.sub_data_count'),
                        '${_record.subDataCount} ${lang.translate('common.items_suffix')}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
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
              lang.translate('data_collection.no_measurement_data'),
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
              Text(label,
                  style: TextStyle(fontSize: 11, color: Colors.grey[600])),
              const SizedBox(height: 4),
              Text(
                value,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
// ...existing code...
