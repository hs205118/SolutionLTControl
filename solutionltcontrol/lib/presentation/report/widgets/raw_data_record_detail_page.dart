import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/core/utils/format_utils.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';

class RawDataRecordDetailPage extends StatelessWidget {
  final RawDataCollectionRecordEntity record;
  final VoidCallback onDelete;
  final VoidCallback onExport;
  final VoidCallback onShare;

  const RawDataRecordDetailPage({
    super.key,
    required this.record,
    required this.onDelete,
    required this.onExport,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final theme = Theme.of(context);
    final allRawData = record.packets
        ?.map((p) => FormatUtils.bytesToAsciiString(p.rawData))
        .join('\n\n');

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('raw_data_report.detail_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: lang.translate('common.share'),
            onPressed: onShare,
          ),
          /*
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: lang.translate('report.export'),
            onPressed: onExport,
          ),
          */
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            tooltip: lang.translate('report.delete'),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogCtx) => AlertDialog(
                  title: Text(lang.translate('report.confirm_delete')),
                  content: Text(lang.translate('report.confirm_delete')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.of(dialogCtx).pop(false),
                        child: Text(lang.translate('common.cancel'))),
                    TextButton(
                        onPressed: () => Navigator.of(dialogCtx).pop(true),
                        style:
                            TextButton.styleFrom(foregroundColor: Colors.red),
                        child: Text(lang.translate('common.confirm'))),
                  ],
                ),
              );
              if (confirmed == true) {
                onDelete();
              }
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(record.showName ?? record.uid,
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(record.createDateTime?.toString().substring(0, 19) ?? ''),
            const Divider(height: 24),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  border: Border.all(color: theme.dividerColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: SizedBox(
                    width: double.infinity, // <-- 新增：强制宽度撑满父容器
                    child: SelectableText(
                      allRawData ?? '',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace', // 使用等宽字体更易读
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
