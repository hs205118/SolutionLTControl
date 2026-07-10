import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';

/// 同步日志详情页面
class SyncLogDetailPage extends StatelessWidget {
  final SyncLogEntity log;

  const SyncLogDetailPage({
    super.key,
    required this.log,
  });

  @override
  Widget build(BuildContext context) {
    final translate = context.read<DownloadLanguageProvider>().translate;
    return Scaffold(
      appBar: AppBar(
        title: Text(translate('sync_log.detail_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: translate('sync_log.copy_tooltip'),
            onPressed: () => _copyLogInfo(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 状态卡片
          _buildStatusCard(translate),
          const SizedBox(height: 16),

          // 基本信息卡片
          _buildBasicInfoCard(context),
          const SizedBox(height: 16),

          // 详细信息卡片
          if (log.details != null) _buildDetailsCard(translate),
          if (log.details != null) const SizedBox(height: 16),

          // 错误信息卡片
          if (log.errorMessage != null) _buildErrorCard(translate),
        ],
      ),
    );
  }

  Widget _buildStatusCard(String Function(String) translate) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: log.getStatusColor()..withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _getStatusIcon(),
                size: 40,
                color: log.getStatusColor(),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              log.getStatusText(translate),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: log.getStatusColor(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              log.getSyncTypeText(translate),
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBasicInfoCard(BuildContext context) {
    final translate = context.read<DownloadLanguageProvider>().translate;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline, size: 20),
                const SizedBox(width: 8),
                Text(
                  translate('sync_log.basic_info'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            _buildInfoRow(translate('sync_log.field.sync_id'), log.uid),
            _buildInfoRow(translate('sync_log.field.table'),
                log.getTableDisplayName(translate)),
            _buildInfoRow(translate('sync_log.field.record_count'),
                '${log.recordCount} ${translate("sync_log.field.record_count_suffix")}'),
            _buildInfoRow(
              translate('sync_log.field.sync_time'),
              DateFormat('yyyy-MM-dd HH:mm:ss').format(log.syncTime),
            ),
            _buildInfoRow(translate('sync_log.field.duration'),
                log.getFormattedDuration()),
            if (log.userCode != null && log.userCode!.isNotEmpty)
              _buildInfoRow(translate('sync_log.field.user'), log.userCode!),
            if (log.deviceId != null && log.deviceId!.isNotEmpty)
              _buildInfoRow(
                  translate('sync_log.field.device_id'), log.deviceId!),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsCard(String Function(String) translate) {
    Map<String, dynamic>? details;
    try {
      details = jsonDecode(log.details!);
    } catch (e) {
      details = null;
    }

    if (details == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.details, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    translate('sync_log.details_title'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Text(
                log.details!,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey[700],
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.details, size: 20),
                const SizedBox(width: 8),
                Text(
                  translate('sync_log.details_title'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            ...details.entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(
                        _formatKey(entry.key),
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey[600],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        entry.value.toString(),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(String Function(String) translate) {
    return Card(
      color: Colors.red[50],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.error_outline, size: 20, color: Colors.red),
                const SizedBox(width: 8),
                Text(
                  translate('sync_log.error_title'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const Divider(height: 24, color: Colors.red),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                log.errorMessage!,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.red,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey[600],
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _getStatusIcon() {
    switch (log.status) {
      case 'Success':
        return Icons.check_circle;
      case 'Failed':
        return Icons.cancel;
      case 'Partial':
        return Icons.warning;
      default:
        return Icons.help;
    }
  }

  String _formatKey(String key) {
    // 将驼峰命名转换为可读格式
    final result = key.replaceAllMapped(
      RegExp(r'([A-Z])'),
      (match) => ' ${match.group(0)}',
    );
    return result.trim();
  }

  void _copyLogInfo(BuildContext context) {
    final translate = context.read<DownloadLanguageProvider>().translate;
    final buffer = StringBuffer();
    buffer.writeln(translate('sync_log.copy.header'));
    buffer.writeln(
        '${translate("sync_log.copy.status")}: ${log.getStatusText(translate)}');
    buffer.writeln(
        '${translate("sync_log.copy.type")}: ${log.getSyncTypeText(translate)}');
    buffer.writeln(
        '${translate("sync_log.copy.table")}: ${log.getTableDisplayName(translate)}');
    buffer.writeln(
        '${translate("sync_log.copy.record_count")}: ${log.recordCount}');
    buffer.writeln(
        '${translate("sync_log.copy.sync_time")}: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(log.syncTime)}');
    buffer.writeln(
        '${translate("sync_log.copy.duration")}: ${log.getFormattedDuration()}');
    if (log.userCode != null)
      buffer.writeln('${translate("sync_log.copy.user")}: ${log.userCode}');
    if (log.deviceId != null)
      buffer
          .writeln('${translate("sync_log.copy.device_id")}: ${log.deviceId}');
    if (log.details != null)
      buffer.writeln('${translate("sync_log.copy.details")}: ${log.details}');
    if (log.errorMessage != null)
      buffer
          .writeln('${translate("sync_log.copy.error")}: ${log.errorMessage}');

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(translate('sync_log.copied_to_clipboard'))),
    );
  }
}
