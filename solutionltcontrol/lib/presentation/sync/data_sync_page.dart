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
        title: Text(lang.translate('data_sync') ?? '数据同步'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadSyncStats,
            tooltip: lang.translate('refresh') ?? '刷新',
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
                                  ? lang.translate('syncing') ?? '同步中...'
                                  : lang.translate('sync_idle') ?? '就绪',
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
              lang.translate('sync_actions') ?? '同步操作',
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
                      lang.translate('full_sync') ?? '完整同步',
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
                      lang.translate('upload_only') ?? '仅上传',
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
                      lang.translate('download_only') ?? '仅下载',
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
              lang.translate('server_sync_summary') ?? '服务器同步摘要',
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
                  lang.translate('total') ?? '总计',
                  summary.totalCount.toString(),
                  Colors.blue,
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  lang.translate('new') ?? '新增',
                  summary.newCount.toString(),
                  Colors.green,
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  lang.translate('updated') ?? '更新',
                  summary.updatedCount.toString(),
                  Colors.orange,
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  lang.translate('deleted') ?? '删除',
                  summary.deletedCount.toString(),
                  Colors.red,
                ),
              ),
            ],
          ),
          if (summary.lastSyncTime != null) ...[
            const SizedBox(height: 4),
            Text(
              '${lang.translate("last_sync") ?? "最后同步"}: ${_formatDateTime(summary.lastSyncTime!)}',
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
              lang.translate('local_sync_stats') ?? '本地同步统计',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            _buildLocalStatRow(
              lang,
              lang.translate('upload_count') ?? '上传次数',
              localStats['upload_count']?.toString() ?? '0',
              Icons.cloud_upload,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('upload_records') ?? '上传记录数',
              localStats['upload_records']?.toString() ?? '0',
              Icons.file_upload,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('download_count') ?? '下载次数',
              localStats['download_count']?.toString() ?? '0',
              Icons.cloud_download,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('download_records') ?? '下载记录数',
              localStats['download_records']?.toString() ?? '0',
              Icons.file_download,
            ),
            _buildLocalStatRow(
              lang,
              lang.translate('failed_count') ?? '失败次数',
              localStats['failed_count']?.toString() ?? '0',
              Icons.error,
              valueColor: Colors.red,
            ),
            if (localStats['last_sync_time'] != null)
              _buildLocalStatRow(
                lang,
                lang.translate('last_sync_time') ?? '最后同步时间',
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
          content: Text('${lang.translate("sync_error") ?? "同步错误"}: $e'),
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
          content: Text('${lang.translate("upload_error") ?? "上传错误"}: $e'),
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
          content: Text('${lang.translate("download_error") ?? "下载错误"}: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  String _getTableDisplayName(String tableName, DownloadLanguageProvider lang) {
    switch (tableName) {
      case 'DataCollectionRecord':
        return lang.translate('collection_records') ?? '数据采集记录';
      case 'RawDataCollectionRecord':
        return lang.translate('raw_collection_records') ?? '原始数据采集记录';
      case 'DataInspectionRecord':
        return lang.translate('inspection_records') ?? '巡检记录';
      default:
        return tableName;
    }
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
