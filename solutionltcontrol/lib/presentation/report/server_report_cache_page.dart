import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/presentation/report/widgets/data_inspection_widget.dart';
import 'package:solutionltcontrol/presentation/report/widgets/monitor_board_report_widget.dart';
import 'package:solutionltcontrol/presentation/report/widgets/raw_data_report_widget.dart';
import 'package:solutionltcontrol/services/api/api_client_http.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:solutionltcontrol/services/sync/server_report_cache_service.dart';

/// 服务器报告只负责刷新数据源；列表、筛选、导出和详情均复用本地报告组件。
class ServerReportCachePage extends StatefulWidget {
  const ServerReportCachePage({super.key});

  @override
  State<ServerReportCachePage> createState() => _ServerReportCachePageState();
}

class _ServerReportCachePageState extends State<ServerReportCachePage> {
  bool _syncing = false;
  String? _error;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  Future<void> _sync() async {
    if (_syncing || !mounted) return;
    final user = context.read<UserProvider>();
    final userCode = user.userCode?.trim() ?? '';
    if (!user.isLoggedIn || userCode.isEmpty) return;
    setState(() {
      _syncing = true;
      _error = null;
    });
    try {
      await ServerReportCacheService(
        database: GetIt.I<AppDatabase>(),
        dataApi: ApiClientHttp(user),
        monitorApi: MonitorBoardApi(user),
      ).syncAll(userCode);
    } catch (error) {
      _error = error.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
          _revision++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final tabs = [
      Tab(text: lang.translate('mb.local_connection')),
      Tab(text: lang.translate('mb.server_connection')),
      Tab(text: lang.translate('lite_collection')),
      Tab(text: lang.translate('inspection')),
    ];
    final pages = <Widget>[
      MonitorBoardReportWidget.serverCache(
        key: ValueKey('server-local-$_revision'),
        serverCacheCategory: ServerReportCategory.localCollection,
      ),
      MonitorBoardReportWidget.serverCache(
        key: ValueKey('server-remote-$_revision'),
        serverCacheCategory: ServerReportCategory.remoteCollection,
      ),
      RawDataReportWidget.serverCache(
        key: ValueKey('server-lite-$_revision'),
      ),
      DataInspectionWidget.serverCache(
        key: ValueKey('server-inspection-$_revision'),
      ),
    ];

    return DefaultTabController(
      length: pages.length,
      child: Column(
        children: [
          TabBar(isScrollable: true, tabs: tabs),
          if (_syncing) const LinearProgressIndicator(),
          if (_error != null)
            MaterialBanner(
              content: Text(
                '${lang.translate('server_report_cache.offline_cache')}: $_error',
              ),
              actions: [
                TextButton(
                  onPressed: _sync,
                  child: Text(lang.translate('refresh')),
                ),
              ],
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _sync,
              child: TabBarView(children: pages),
            ),
          ),
        ],
      ),
    );
  }
}
