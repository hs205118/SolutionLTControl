import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:solutionltcontrol/services/sync/sync_service.dart';

/// 数据同步页面
class DataSyncPage extends StatefulWidget {
  const DataSyncPage({Key? key}) : super(key: key);

  @override
  State<DataSyncPage> createState() => _DataSyncPageState();
}

class _DataSyncPageState extends State<DataSyncPage> {
  DateTime? _lastSyncTime;
  bool _isLoadingStats = false;

  @override
  void initState() {
    super.initState();
    _loadSyncStats();
  }

  Future<void> _loadSyncStats() async {
    setState(() => _isLoadingStats = true);

    try {
      final syncService = context.read<SyncService>();
      final latestSyncTime = await syncService.getLatestSyncTime();

      if (mounted) {
        setState(() {
          _lastSyncTime = latestSyncTime;
        });
      }
    } catch (e) {
      debugPrint('加载同步统计失败: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingStats = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<DownloadLanguageProvider>(context);
    final syncService = context.read<SyncService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('data_sync')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadSyncStats,
            tooltip: lang.translate('refresh'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSyncStats,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 同步状态卡片
              _buildSyncStatusCard(context, lang, syncService),

              const SizedBox(height: 16),

              // 同步操作按钮
              _buildSyncActionsCard(context, lang, syncService),
            ],
          ),
        ),
      ),
    );
  }

  /// 同步状态卡片
  Widget _buildSyncStatusCard(
    BuildContext context,
    DownloadLanguageProvider lang,
    SyncService syncService,
  ) {
    return ChangeNotifierProvider.value(
      value: syncService,
      child: Consumer<SyncService>(
        builder: (context, service, child) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        service.isSyncing ? Icons.sync : Icons.cloud_done,
                        color: service.isSyncing
                            ? Theme.of(context).primaryColor
                            : Colors.green,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              service.isSyncing
                                  ? lang.translate('syncing')
                                  : lang.translate('sync_idle'),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (service.syncStatus.isNotEmpty)
                              Text(
                                service.syncStatus,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[600],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (service.isSyncing) ...[
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: service.syncProgress,
                      backgroundColor: Colors.grey[200],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(service.syncProgress * 100).toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                  // 显示最后同步时间
                  if (!service.isSyncing && _lastSyncTime != null) ...[
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.access_time,
                            size: 16, color: Colors.grey[600]),
                        const SizedBox(width: 8),
                        Text(
                          '${lang.translate("last_sync")}: ${_formatDateTime(_lastSyncTime!)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  ],
                  // 显示加载状态
                  if (_isLoadingStats && !service.isSyncing) ...[
                    const SizedBox(height: 12),
                    const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 同步操作按钮卡片
  Widget _buildSyncActionsCard(
    BuildContext context,
    DownloadLanguageProvider lang,
    SyncService syncService,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              lang.translate('sync_actions'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: syncService.isSyncing
                  ? null
                  : () => _performFullSync(context, lang, syncService),
              icon: const Icon(Icons.sync),
              label: Text(
                lang.translate('full_sync'),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 执行完整同步
  Future<void> _performFullSync(
    BuildContext context,
    DownloadLanguageProvider lang,
    SyncService syncService,
  ) async {
    try {
      final result = await syncService.performFullSync(showProgress: true);

      if (!mounted) return;

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.success ? Colors.green : Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );

      if (result.success) {
        await _loadSyncStats();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${lang.translate("sync_error")}: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
