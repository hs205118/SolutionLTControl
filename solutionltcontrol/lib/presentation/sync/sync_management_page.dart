import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/presentation/sync/widgets/sync_log_detail_page.dart';

import '../../config/download_language_provider.dart';
import '../../data/entity/sync_log_entity.dart';
import '../../services/sync/data_sync_service.dart';

/// 同步管理页面
class SyncManagementPage extends StatefulWidget {
  const SyncManagementPage({super.key});

  @override
  State<SyncManagementPage> createState() => _SyncManagementPageState();
}

class _SyncManagementPageState extends State<SyncManagementPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final DataSyncService _syncService = DataSyncService();

  bool _isSyncing = false;
  String? _syncMessage;
  List<SyncSummary> _summaries = [];
  Map<String, dynamic> _syncStats = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final summaries = await _syncService.getSyncSummary();
      final stats = await _syncService.db.getSyncStats();

      if (mounted) {
        setState(() {
          _summaries = summaries;
          _syncStats = stats;
        });
      }
    } catch (e) {
      debugPrint('加载同步数据失败: $e');
    }
  }

  Future<void> _handleUpload() async {
    if (_isSyncing) return;

    setState(() {
      _isSyncing = true;
      _syncMessage = '正在上传数据到服务器...';
    });

    try {
      final result = await _syncService.syncUploadToServer(
        showProgress: true,
        onProgress: (message) {
          if (mounted) {
            setState(() {
              _syncMessage = message;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _syncMessage = result.message;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: result.success ? Colors.green : Colors.red,
          ),
        );

        await _loadData();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _syncMessage = '上传失败: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _handleDownload() async {
    if (_isSyncing) return;

    setState(() {
      _isSyncing = true;
      _syncMessage = '正在从服务器下载数据...';
    });

    try {
      final result = await _syncService.syncDownloadFromServer(
        showProgress: true,
        onProgress: (message) {
          if (mounted) {
            setState(() {
              _syncMessage = message;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _syncMessage = result.message;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: result.success ? Colors.green : Colors.red,
          ),
        );

        await _loadData();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _syncMessage = '下载失败: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<DownloadLanguageProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('数据同步管理'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard), text: '概览'),
            Tab(icon: Icon(Icons.cloud_upload), text: '上传'),
            Tab(icon: Icon(Icons.cloud_download), text: '下载'),
          ],
        ),
      ),
      body: Column(
        children: [
          // 同步操作按钮栏
          _buildSyncActionsBar(),

          // 同步状态提示
          if (_isSyncing || _syncMessage != null) _buildSyncStatusBar(),

          // TabBarView
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(),
                _buildUploadTab(),
                _buildDownloadTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncActionsBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        border: Border(
          bottom: BorderSide(color: Colors.grey[300]!),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: _isSyncing ? null : _handleUpload,
              icon: const Icon(Icons.cloud_upload),
              label: const Text('上传到服务器'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: _isSyncing ? null : _handleDownload,
              icon: const Icon(Icons.cloud_download),
              label: const Text('从服务器下载'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncStatusBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: _isSyncing ? Colors.blue[50] : Colors.green[50],
      child: Row(
        children: [
          if (_isSyncing)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          if (!_isSyncing)
            Icon(
              Icons.check_circle,
              color: Colors.green[700],
              size: 20,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _syncMessage ?? '',
              style: TextStyle(
                color: _isSyncing ? Colors.blue[900] : Colors.green[900],
                fontSize: 13,
              ),
            ),
          ),
          if (!_isSyncing)
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: () {
                setState(() {
                  _syncMessage = null;
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 同步统计卡片
          _buildStatsCard(),
          const SizedBox(height: 16),

          // 数据摘要列表
          ..._summaries.map((summary) => _buildSummaryCard(summary)),
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.bar_chart, size: 20),
                SizedBox(width: 8),
                Text(
                  '同步统计',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    '上传次数',
                    '${_syncStats['upload_count'] ?? 0}',
                    Icons.cloud_upload,
                    Colors.blue,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    '下载次数',
                    '${_syncStats['download_count'] ?? 0}',
                    Icons.cloud_download,
                    Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    '上传记录',
                    '${_syncStats['upload_records'] ?? 0}',
                    Icons.file_upload,
                    Colors.orange,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    '下载记录',
                    '${_syncStats['download_records'] ?? 0}',
                    Icons.file_download,
                    Colors.purple,
                  ),
                ),
              ],
            ),
            if (_syncStats['last_sync_time'] != null) ...[
              const Divider(height: 24),
              Row(
                children: [
                  const Icon(Icons.access_time, size: 16, color: Colors.grey),
                  const SizedBox(width: 8),
                  Text(
                    '最后同步: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.parse(_syncStats['last_sync_time']))}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(
      String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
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

  Widget _buildSummaryCard(SyncSummary summary) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
          child: Icon(
            _getTableIcon(summary.tableName),
            color: Theme.of(context).primaryColor,
          ),
        ),
        title: Text(
          summary.getTableDisplayName(),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text('总计: ${summary.totalCount} | 未同步: ${summary.newCount}'),
            if (summary.lastSyncTime != null)
              Text(
                '最后同步: ${DateFormat('MM-dd HH:mm').format(summary.lastSyncTime!)}',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
          ],
        ),
        trailing: summary.newCount > 0
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${summary.newCount}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            : const Icon(Icons.check_circle, color: Colors.green),
      ),
    );
  }

  IconData _getTableIcon(String tableName) {
    switch (tableName) {
      case 'DataCollectionRecord':
        return Icons.data_usage;
      case 'RawDataCollectionRecord':
        return Icons.storage;
      case 'DataInspectionRecord':
        return Icons.assignment;
      default:
        return Icons.table_chart;
    }
  }

  Widget _buildUploadTab() {
    return SyncLogListView(
      syncType: 'Upload',
      onRefresh: _loadData,
    );
  }

  Widget _buildDownloadTab() {
    return SyncLogListView(
      syncType: 'Download',
      onRefresh: _loadData,
    );
  }
}

/// 同步日志列表视图
class SyncLogListView extends StatefulWidget {
  final String syncType;
  final VoidCallback onRefresh;

  const SyncLogListView({
    super.key,
    required this.syncType,
    required this.onRefresh,
  });

  @override
  State<SyncLogListView> createState() => _SyncLogListViewState();
}

class _SyncLogListViewState extends State<SyncLogListView> {
  final DataSyncService _syncService = DataSyncService();
  final ScrollController _scrollController = ScrollController();

  List<SyncLogEntity> _logs = [];
  int _page = 0;
  bool _isLoading = false;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _loadLogs();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _loadLogs() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _page = 0;
      _logs.clear();
    });

    try {
      final logs = await _syncService.db.querySyncLogs(
        syncType: widget.syncType,
        page: 0,
        pageSize: 20,
      );

      if (mounted) {
        setState(() {
          _logs = logs;
          _hasMore = logs.length >= 20;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || !_hasMore) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final logs = await _syncService.db.querySyncLogs(
        syncType: widget.syncType,
        page: _page + 1,
        pageSize: 20,
      );

      if (mounted) {
        setState(() {
          _page++;
          _logs.addAll(logs);
          _hasMore = logs.length >= 20;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_logs.isEmpty && !_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              '暂无${widget.syncType == 'Upload' ? '上传' : '下载'}记录',
              style: TextStyle(color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadLogs,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(8),
        itemCount: _logs.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _logs.length) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              ),
            );
          }

          final log = _logs[index];
          return _buildLogCard(log);
        },
      ),
    );
  }

  Widget _buildLogCard(SyncLogEntity log) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => SyncLogDetailPage(log: log),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: log.getStatusColor().withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      log.getStatusText(),
                      style: TextStyle(
                        color: log.getStatusColor(),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      log.getTableDisplayName(),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    '${log.recordCount} 条',
                    style: TextStyle(
                      color: Colors.grey[700],
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.access_time, size: 14, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('yyyy-MM-dd HH:mm:ss').format(log.syncTime),
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                  const Spacer(),
                  Icon(Icons.timer, size: 14, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text(
                    log.getFormattedDuration(),
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                ],
              ),
              if (log.errorMessage != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red[50],
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          size: 16, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          log.errorMessage!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.red,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
