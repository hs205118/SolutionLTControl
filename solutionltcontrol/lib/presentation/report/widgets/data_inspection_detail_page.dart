import 'package:flutter/material.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';

class DataInspectionDetailPage extends StatelessWidget {
  final DataInspectionRecordEntity record;
  final VoidCallback onDelete;
  final VoidCallback onExport;
  final Function(String) onPacketDelete;

  const DataInspectionDetailPage({
    Key? key,
    required this.record,
    required this.onDelete,
    required this.onExport,
    required this.onPacketDelete,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('巡检详情'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: onExport,
            tooltip: '导出',
          ),
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('确认删除'),
                  content: const Text('确定要删除这条巡检记录吗？'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('确定'),
                    ),
                  ],
                ),
              );

              if (confirmed == true) {
                onDelete();
              }
            },
            tooltip: '删除',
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
                    Text('基本信息', style: Theme.of(context).textTheme.titleLarge),
                    const Divider(),
                    _buildInfoRow(
                      context,
                      Icons.assignment,
                      '巡检名称',
                      record.inspecetionName ?? '未命名巡检',
                    ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                      context,
                      Icons.access_time,
                      '巡检时间',
                      record.inspectionTime?.toString().substring(0, 19) ?? '无',
                    ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                      context,
                      Icons.person,
                      '巡检人',
                      record.inspecetionPerson ?? '无',
                    ),
                    if (record.inspecetionMark != null &&
                        record.inspecetionMark!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildInfoRow(
                        context,
                        Icons.note,
                        '巡检备注',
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
                '测试点 (${record.points?.length ?? 0} 个)',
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
                        ).primaryColor.withOpacity(0.1),
                        child: Icon(
                          Icons.location_on,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                      title: Text(
                        point.pointName ?? '未命名测试点',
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
                                title: Text(
                                  packet.mtName ?? '未知测量项',
                                  style: const TextStyle(fontSize: 14),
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
                                          '${packet.uniteName ?? ''}: ${packet.value ?? ''}',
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
                                      builder: (context) => AlertDialog(
                                        title: const Text('确认删除'),
                                        content: const Text('确定要删除这条测量数据吗？'),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.of(
                                              context,
                                            ).pop(false),
                                            child: const Text('取消'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(context).pop(true),
                                            style: TextButton.styleFrom(
                                              foregroundColor: Colors.red,
                                            ),
                                            child: const Text('确定'),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (confirmed == true) {
                                      onPacketDelete(packet.uid!);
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
                                '暂无测量数据',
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
                      Text('暂无测试点', style: TextStyle(color: Colors.grey[600])),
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
