import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/format_utils.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';
import 'package:solutionltcontrol/services/api/api_client_http.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:solutionltcontrol/services/sync/server_report_cache_service.dart';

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
      final service = ServerReportCacheService(
        database: GetIt.I<AppDatabase>(),
        dataApi: ApiClientHttp(user),
        monitorApi: MonitorBoardApi(user),
      );
      await service.syncAll(userCode);
      if (!mounted) return;
      setState(() => _revision++);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _revision++;
      });
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final tabs = <Tab>[];
    final pages = <Widget>[];

    void add(String label, String category) {
      tabs.add(Tab(text: label));
      pages.add(ServerReportCacheList(
        category: category,
        revision: _revision,
        onRefresh: _sync,
      ));
    }

    add(
      lang.translate('mb.local_connection'),
      ServerReportCategory.localCollection,
    );
    add(
      lang.translate('mb.server_connection'),
      ServerReportCategory.remoteCollection,
    );
    add(
      lang.translate('lite_collection'),
      ServerReportCategory.liteCollection,
    );
    add(
      lang.translate('inspection'),
      ServerReportCategory.inspection,
    );

    return DefaultTabController(
      length: pages.length,
      child: Column(
        children: [
          TabBar(isScrollable: tabs.length > 3, tabs: tabs),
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
          Expanded(child: TabBarView(children: pages)),
        ],
      ),
    );
  }
}

class ServerReportCacheList extends StatefulWidget {
  final String category;
  final int revision;
  final Future<void> Function() onRefresh;

  const ServerReportCacheList({
    super.key,
    required this.category,
    required this.revision,
    required this.onRefresh,
  });

  @override
  State<ServerReportCacheList> createState() => _ServerReportCacheListState();
}

class _ServerReportCacheListState extends State<ServerReportCacheList> {
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ServerReportCacheList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision ||
        oldWidget.category != widget.category) {
      _load();
    }
  }

  Future<void> _load() async {
    final userCode = context.read<UserProvider>().userCode?.trim() ?? '';
    final rows = await GetIt.I<AppDatabase>().getServerReportCache(
      userCode: userCode,
      category: widget.category,
    );
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  Future<void> _refresh() async {
    await widget.onRefresh();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _refresh,
      child: _rows.isEmpty
          ? ListView(
              children: [
                SizedBox(
                  height: 320,
                  child: Center(child: Text(lang.translate('report.no_data'))),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: _rows.length,
              itemBuilder: (context, index) {
                final row = _rows[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.cloud_done, color: Colors.green),
                    title: Text(row['title']?.toString().isNotEmpty == true
                        ? row['title'].toString()
                        : row['serverId'].toString()),
                    subtitle: Text(
                      _displayTime(row['reportTime']?.toString()),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ServerCachedReportDetailPage(
                          cacheRow: row,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  String _displayTime(String? value) {
    if (value == null || value.isEmpty) return '';
    return value.length > 19 ? value.substring(0, 19) : value;
  }
}

class ServerCachedReportDetailPage extends StatelessWidget {
  final Map<String, dynamic> cacheRow;

  const ServerCachedReportDetailPage({super.key, required this.cacheRow});

  @override
  Widget build(BuildContext context) {
    final category = cacheRow['category']?.toString() ?? '';
    final detail = _decode(cacheRow['detailJson']) ?? const {};
    return Scaffold(
      appBar: AppBar(title: Text(cacheRow['title']?.toString() ?? '')),
      body: switch (category) {
        ServerReportCategory.inspection => _inspectionDetail(detail),
        ServerReportCategory.liteCollection => _rawDetail(detail),
        _ => _monitorDetail(detail),
      },
    );
  }

  Widget _inspectionDetail(Map<String, dynamic> detail) {
    final record = DataInspectionRecordEntity.fromMap(detail);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (record.location?.isNotEmpty == true) Text(record.location!),
        if (record.inspectionPerson?.isNotEmpty == true)
          Text(record.inspectionPerson!),
        const SizedBox(height: 8),
        for (final point in record.points ?? const [])
          Card(
            child: ExpansionTile(
              title: Text(point.pointName ?? point.uid),
              subtitle: Text(point.mtName ?? point.showName ?? ''),
              children: [
                for (final packet in point.packets ?? const [])
                  ListTile(
                    dense: true,
                    title: Text(packet.value?.toString() ?? ''),
                    subtitle: Text(
                      packet.createDateTime?.toString().substring(0, 19) ?? '',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _rawDetail(Map<String, dynamic> detail) {
    final record = RawDataCollectionRecordEntity.fromMap(detail);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final packet in record.packets ?? const [])
          Card(
            child: ListTile(
              title: SelectableText(
                FormatUtils.bytesToAsciiString(packet.rawData),
              ),
              subtitle: Text(
                packet.createDateTime?.toString().substring(0, 19) ?? '',
              ),
            ),
          ),
      ],
    );
  }

  Widget _monitorDetail(Map<String, dynamic> detail) {
    final report = (detail['Report'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final rows = ((detail['Data'] as List?) ??
            (detail['ChartPoints'] as List?) ??
            const [])
        .whereType<Map>();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(report['DeviceName']?.toString() ?? ''),
        const SizedBox(height: 8),
        for (final raw in rows)
          Builder(builder: (_) {
            final row = Map<String, dynamic>.from(raw);
            return ListTile(
              dense: true,
              title: Text(
                (row['ShowValue'] ?? row['Value'] ?? '').toString(),
              ),
              subtitle: Text(
                (row['MeasuredAt'] ?? row['ReceiveTime'] ?? '').toString(),
              ),
            );
          }),
      ],
    );
  }

  Map<String, dynamic>? _decode(Object? value) {
    if (value is! String || value.isEmpty) return null;
    final decoded = jsonDecode(value);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }
}
