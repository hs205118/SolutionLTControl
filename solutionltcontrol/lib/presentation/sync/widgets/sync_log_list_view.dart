import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/entity/sync_log_entity.dart';
import 'package:solutionltcontrol/presentation/sync/widgets/sync_log_detail_page.dart';
import 'package:solutionltcontrol/services/sync/sync_service.dart';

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
  final ScrollController _scrollController = ScrollController();

  List<SyncLogEntity> _logs = [];
  int _page = 0;
  bool _isLoading = false;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    // 延迟加载，确保 context 可用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadLogs();
    });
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
      final syncService = context.read<SyncService>();
      final logs = await syncService.db.querySyncLogs(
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
      debugPrint('加载日志失败: $e');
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
      final syncService = context.read<SyncService>();
      final logs = await syncService.db.querySyncLogs(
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
      debugPrint('加载更多日志失败: $e');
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
              widget.syncType == 'Upload'
                  ? context
                      .read<DownloadLanguageProvider>()
                      .translate('sync_log.no_upload_records')
                  : context
                      .read<DownloadLanguageProvider>()
                      .translate('sync_log.no_download_records'),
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
    final translate = context.read<DownloadLanguageProvider>().translate;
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
                      color: log.getStatusColor()..withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      log.getStatusText(translate),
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
                      log.getTableDisplayName(
                          context.read<DownloadLanguageProvider>().translate),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    '${log.recordCount} ${translate("sync_log.field.record_count_suffix")}',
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
