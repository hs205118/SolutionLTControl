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
  List<SyncSummary>? _syncSummary;
  Map<String, dynamic>? _syncStats;
  bool _isLoadingStats = false;

  @override
  void initState() {
    super.initState();
    _loadSyncStats();
  }

  Future<void> _loadSyncStats() async {
    setState(() => _isLoadingStats = true);

    try {
      final syncService = context.read<SyncService>(); // 修改：从 context 获取
      final summary = await syncService.getSyncSummary();
      final stats = await syncService.getSyncStats();

      if (mounted) {
        setState(() {
          _syncSummary = summary;
          _syncStats = stats;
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

              const SizedBox(height: 16),

              // 同步统计
              if (_isLoadingStats)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                )
              else ...[
                _buildSyncSummaryCard(context, lang),
                const SizedBox(height: 16),
                _buildLocalStatsCard(context, lang),
              ],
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.translate('sync_actions'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: syncService.isSyncing
                        ? null
                        : () => _performFullSync(context, lang, syncService),
                    icon: const Icon(Icons.sync),
                    label: Text(
                      lang.translate('full_sync'),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: syncService.isSyncing
                        ? null
                        : () => _performUpload(context, lang, syncService),
                    icon: const Icon(Icons.cloud_upload),
                    label: Text(
                      lang.translate('upload_only'),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: syncService.isSyncing
                        ? null
                        : () => _performDownload(context, lang, syncService),
                    icon: const Icon(Icons.cloud_download),
                    label: Text(
                      lang.translate('download_only'),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 同步摘要卡片
  Widget _buildSyncSummaryCard(
      BuildContext context, DownloadLanguageProvider lang) {
    if (_syncSummary == null || _syncSummary!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.translate('server_sync_summary'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            ..._syncSummary!.map((summary) => _buildSummaryItem(
                  context,
                  lang,
                  summary,
                )),
          ],
        ),
      ),
    );
  }

  /// 单个摘要项
  Widget _buildSummaryItem(
    BuildContext context,
    DownloadLanguageProvider lang,
    SyncSummary summary,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _getTableDisplayName(summary.tableName, lang),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildStatItem(
                  lang.translate('total'),
                  summary.totalCount.toString(),
                  Colors.blue,
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  lang.translate('new'),
                  summary.newCount.toString(),
                  Colors.green,
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  lang.translate('updated'),
                  summary.updatedCount.toString(),
                  Colors.orange,
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  lang.translate('deleted'),
                  summary.deletedCount.toString(),
                  Colors.red,
                ),
              ),
            ],
          ),
          if (summary.lastSyncTime != null) ...[
            const SizedBox(height: 4),
            Text(
              '${lang.translate("last_sync")}: ${_formatDateTime(summary.lastSyncTime!)}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
          ],
          const Divider(height: 24),
        ],
      ),
    );
  }

  /// 本地统计卡片
  Widget _buildLocalStatsCard(
      BuildContext context, DownloadLanguageProvider lang) {
    if (_syncStats == null || _syncStats!['local'] == null) {
      return const SizedBox.shrink();
    }

    final localStats = _syncStats!['local'] as Map<String, dynamic>;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.translate('local_sync_stats'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            _buildLocalStatRow(
              lang,
              lang.translate('upload_count'),
              localStats['upload_count']?.toString() ?? '0',
              Icons.cloud_upload,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('upload_records'),
              localStats['upload_records']?.toString() ?? '0',
              Icons.file_upload,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('download_count'),
              localStats['download_count']?.toString() ?? '0',
              Icons.cloud_download,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('download_records'),
              localStats['download_records']?.toString() ?? '0',
              Icons.file_download,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('failed_count'),
              localStats['failed_count']?.toString() ?? '0',
              Icons.error,
              valueColor: Colors.red,
            ),
            if (localStats['last_sync_time'] != null)
              _buildLocalStatRow(
                lang,
                lang.translate('last_sync_time'),
                _formatDateTime(DateTime.parse(localStats['last_sync_time'])),
                Icons.access_time,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocalStatRow(
    DownloadLanguageProvider lang,
    String label,
    String value,
    IconData icon, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey[600]),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 14),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
          ),
        ),
      ],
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
          duration: const Duration(seconds: 1),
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

  /// 执行上传
  Future<void> _performUpload(
    BuildContext context,
    DownloadLanguageProvider lang,
    SyncService syncService,
  ) async {
    try {
      final result = await syncService.syncUploadToServer(showProgress: true);

      if (!mounted) return;

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.success ? Colors.green : Colors.orange,
          duration: const Duration(seconds: 1),
        ),
      );

      await _loadSyncStats();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${lang.translate("upload_error")}: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// 执行下载
  Future<void> _performDownload(
    BuildContext context,
    DownloadLanguageProvider lang,
    SyncService syncService,
  ) async {
    try {
      final result =
          await syncService.syncDownloadFromServer(showProgress: true);

      if (!mounted) return;

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.success ? Colors.green : Colors.orange,
          duration: const Duration(seconds: 1),
        ),
      );

      await _loadSyncStats();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${lang.translate("download_error")}: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  String _getTableDisplayName(String tableName, DownloadLanguageProvider lang) {
    switch (tableName) {
      case 'DataCollectionRecord':
        return lang.translate('collection_records');
      case 'RawDataCollectionRecord':
        return lang.translate('raw_collection_records');
      case 'DataInspectionRecord':
        return lang.translate('inspection_records');
      default:
        return tableName;
    }
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
