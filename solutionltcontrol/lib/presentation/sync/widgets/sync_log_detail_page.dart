import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('同步日志详情'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: '复制日志信息',
            onPressed: () => _copyLogInfo(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 状态卡片
          _buildStatusCard(),
          const SizedBox(height: 16),

          // 基本信息卡片
          _buildBasicInfoCard(),
          const SizedBox(height: 16),

          // 详细信息卡片
          if (log.details != null) _buildDetailsCard(),
          if (log.details != null) const SizedBox(height: 16),

          // 错误信息卡片
          if (log.errorMessage != null) _buildErrorCard(),
        ],
      ),
    );
  }

  Widget _buildStatusCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: log.getStatusColor().withOpacity(0.1),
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
              log.getStatusText(),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: log.getStatusColor(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              log.getSyncTypeText(),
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

  Widget _buildBasicInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.info_outline, size: 20),
                SizedBox(width: 8),
                Text(
                  '基本信息',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            _buildInfoRow('同步ID', log.uid),
            _buildInfoRow('数据表', log.getTableDisplayName()),
            _buildInfoRow('记录数', '${log.recordCount} 条'),
            _buildInfoRow(
              '同步时间',
              DateFormat('yyyy-MM-dd HH:mm:ss').format(log.syncTime),
            ),
            _buildInfoRow('耗时', log.getFormattedDuration()),
            if (log.userCode != null && log.userCode!.isNotEmpty)
              _buildInfoRow('用户', log.userCode!),
            if (log.deviceId != null && log.deviceId!.isNotEmpty)
              _buildInfoRow('设备ID', log.deviceId!),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsCard() {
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
              const Row(
                children: [
                  Icon(Icons.details, size: 20),
                  SizedBox(width: 8),
                  Text(
                    '详细信息',
                    style: TextStyle(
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
            const Row(
              children: [
                Icon(Icons.details, size: 20),
                SizedBox(width: 8),
                Text(
                  '详细信息',
                  style: TextStyle(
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
            }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard() {
    return Card(
      color: Colors.red[50],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.error_outline, size: 20, color: Colors.red),
                SizedBox(width: 8),
                Text(
                  '错误信息',
                  style: TextStyle(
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
    final buffer = StringBuffer();
    buffer.writeln('=== 同步日志详情 ===');
    buffer.writeln('状态: ${log.getStatusText()}');
    buffer.writeln('类型: ${log.getSyncTypeText()}');
    buffer.writeln('数据表: ${log.getTableDisplayName()}');
    buffer.writeln('记录数: ${log.recordCount}');
    buffer.writeln(
        '同步时间: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(log.syncTime)}');
    buffer.writeln('耗时: ${log.getFormattedDuration()}');
    if (log.userCode != null) buffer.writeln('用户: ${log.userCode}');
    if (log.deviceId != null) buffer.writeln('设备ID: ${log.deviceId}');
    if (log.details != null) buffer.writeln('详情: ${log.details}');
    if (log.errorMessage != null) buffer.writeln('错误: ${log.errorMessage}');

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('日志信息已复制到剪贴板')),
    );
  }
}
