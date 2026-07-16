import 'dart:convert';

import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/services/api/api_client_http.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:solutionltcontrol/services/report/measurement_report_cache_service.dart';

class ServerReportCategory {
  static const localCollection = 'localCollection';
  static const remoteCollection = 'remoteCollection';
  static const liteCollection = 'liteCollection';
  static const inspection = 'inspection';

  static const all = [
    localCollection,
    remoteCollection,
    liteCollection,
    inspection,
  ];
}

/// 将服务器报告镜像到独立 SQLite 缓存，不覆盖当前设备产生的本地报告。
class ServerReportCacheService {
  final AppDatabase database;
  final ApiClientHttp dataApi;
  final MonitorBoardApi monitorApi;

  const ServerReportCacheService({
    required this.database,
    required this.dataApi,
    required this.monitorApi,
  });

  Future<void> syncAll(String userCode) async {
    final errors = <Object>[];
    try {
      await _syncMonitorReports(userCode);
    } catch (error, stackTrace) {
      errors.add(error);
      Log.e(
        '[ServerReportCache] 本地/远程采集服务器缓存刷新失败',
        error: error,
        stackTrace: stackTrace,
      );
    }
    try {
      await _syncLiteAndInspectionReports(userCode);
    } catch (error, stackTrace) {
      errors.add(error);
      Log.e(
        '[ServerReportCache] 精简/巡检服务器缓存刷新失败',
        error: error,
        stackTrace: stackTrace,
      );
    }
    if (errors.isNotEmpty) {
      throw StateError(errors.map((error) => '$error').join('; '));
    }
  }

  Future<void> _syncMonitorReports(String userCode) async {
    final oldSessionIds = <int>{};
    for (final category in [
      ServerReportCategory.localCollection,
      ServerReportCategory.remoteCollection,
    ]) {
      for (final row in await database.getServerReportCache(
        userCode: userCode,
        category: category,
      )) {
        final id = int.tryParse(row['serverId']?.toString() ?? '');
        if (id != null) oldSessionIds.add(id);
      }
    }
    final snapshot = await monitorApi.snapshot();
    final data = (snapshot['Data'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final devices = ((data['Devices'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final rowsByCategory = <String, List<Map<String, dynamic>>>{
      ServerReportCategory.localCollection: [],
      ServerReportCategory.remoteCollection: [],
    };

    for (final device in devices) {
      final deviceId = (device['DeviceId'] as num?)?.toInt();
      if (deviceId == null) continue;
      var page = 1;
      while (true) {
        final response = await monitorApi.reportsPaged(
          deviceId,
          page: page,
          perPage: 100,
        );
        final reports = ((response['Data'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        for (final report in reports) {
          final source = (report['SourceType'] ?? device['SourceType'])
              ?.toString()
              .toLowerCase();
          final category = source == 'local'
              ? ServerReportCategory.localCollection
              : ServerReportCategory.remoteCollection;
          final serverId = report['SessionId']?.toString() ?? '';
          if (serverId.isEmpty) continue;
          final existing = await database.getServerReportCacheItem(
            userCode: userCode,
            category: category,
            serverId: serverId,
          );
          final version = (report['ReportVersion'] ??
                  report['CurrentReportVersion'] ??
                  report['UpdatedAt'] ??
                  report['SavedAt'] ??
                  '')
              .toString();
          final updatedAt =
              (report['UpdatedAt'] ?? report['SavedAt'] ?? '').toString();
          Map<String, dynamic> detail;
          if (existing != null &&
              existing['version']?.toString() == version &&
              existing['updatedAt']?.toString() == updatedAt) {
            detail = _decode(existing['detailJson']) ?? const {};
          } else {
            final reportVersion =
                (report['ReportVersion'] as num?)?.toInt() ?? 0;
            if (report['ReportStatus'] == 'READY' && reportVersion > 0) {
              try {
                final rows = await MeasurementReportCacheService(monitorApi)
                    .readMeasurementRows(
                  sessionId: int.parse(serverId),
                  streamId: deviceId,
                  limit: 5000,
                );
                detail = {
                  'Success': true,
                  'Report': report,
                  'Data': rows,
                  'ChartPoints': rows,
                  'Total': report['RecordCount'] ?? rows.length,
                  'Storage': 'local_sqlite',
                };
              } catch (error, stackTrace) {
                Log.e(
                  '[ServerReportCache] SQLite 报告文件缓存失败，回退详情接口: '
                  '$serverId',
                  error: error,
                  stackTrace: stackTrace,
                );
                detail = await monitorApi.reportDetail(int.parse(serverId));
              }
            } else {
              detail = await monitorApi.reportDetail(int.parse(serverId));
            }
            detail['Device'] = device;
          }
          rowsByCategory[category]!.add(_cacheRow(
            userCode: userCode,
            category: category,
            serverId: serverId,
            version: version,
            updatedAt: updatedAt,
            title: report['ReportName']?.toString() ?? '',
            reportTime:
                (report['SavedAt'] ?? report['EndedAt'] ?? '').toString(),
            summary: {...report, 'Device': device},
            detail: detail,
          ));
        }
        final pages = (response['Pages'] as num?)?.toInt() ?? page;
        if (reports.isEmpty || page >= pages) break;
        page++;
      }
    }

    for (final entry in rowsByCategory.entries) {
      await database.replaceServerReportCategoryCache(
        userCode: userCode,
        category: entry.key,
        rows: entry.value,
      );
    }
    final currentSessionIds = rowsByCategory.values
        .expand((rows) => rows)
        .map((row) => int.tryParse(row['serverId']?.toString() ?? ''))
        .whereType<int>()
        .toSet();
    for (final deletedId in oldSessionIds.difference(currentSessionIds)) {
      await MeasurementReportCacheService(monitorApi).remove(deletedId);
    }
  }

  Future<void> _syncLiteAndInspectionReports(String userCode) async {
    final manifest = await dataApi.fetchServerReportCacheManifest();
    final existingByKey = <String, Map<String, dynamic>>{};
    for (final category in [
      ServerReportCategory.liteCollection,
      ServerReportCategory.inspection,
    ]) {
      for (final row in await database.getServerReportCache(
        userCode: userCode,
        category: category,
      )) {
        existingByKey['$category:${row['serverId']}'] = row;
      }
    }

    final changed = <Map<String, String>>[];
    for (final item in manifest) {
      final category = item['Category']?.toString() ?? '';
      final serverId = item['ServerId']?.toString() ?? '';
      final existing = existingByKey['$category:$serverId'];
      if (existing == null ||
          existing['version']?.toString() != item['Version']?.toString() ||
          existing['updatedAt']?.toString() !=
              (item['UpdatedAt']?.toString() ?? '')) {
        changed.add({'Category': category, 'ServerId': serverId});
      }
    }

    final downloadedByKey = <String, Map<String, dynamic>>{};
    for (var offset = 0; offset < changed.length; offset += 50) {
      final end = offset + 50 < changed.length ? offset + 50 : changed.length;
      final downloaded = await dataApi.downloadServerReportCacheItems(
        changed.sublist(offset, end),
      );
      for (final item in downloaded) {
        final summary = (item['Summary'] as Map?)?.cast<String, dynamic>();
        if (summary == null) continue;
        downloadedByKey['${summary['Category']}:${summary['ServerId']}'] = item;
      }
    }

    for (final category in [
      ServerReportCategory.liteCollection,
      ServerReportCategory.inspection,
    ]) {
      final rows = <Map<String, dynamic>>[];
      for (final summary in manifest.where(
        (item) => item['Category']?.toString() == category,
      )) {
        final serverId = summary['ServerId']?.toString() ?? '';
        final key = '$category:$serverId';
        final downloaded = downloadedByKey[key];
        final existing = existingByKey[key];
        final detail = downloaded == null
            ? _decode(existing?['detailJson'])
            : (downloaded['Detail'] as Map?)?.cast<String, dynamic>();
        if (detail == null) {
          Log.w('[ServerReportCache] 报告详情下载缺失: $key');
          continue;
        }
        rows.add(_cacheRow(
          userCode: userCode,
          category: category,
          serverId: serverId,
          version: summary['Version']?.toString() ?? '',
          updatedAt: summary['UpdatedAt']?.toString() ?? '',
          title: summary['Title']?.toString() ?? '',
          reportTime: summary['ReportTime']?.toString() ?? '',
          summary: summary,
          detail: detail,
        ));
      }
      await database.replaceServerReportCategoryCache(
        userCode: userCode,
        category: category,
        rows: rows,
      );
    }
  }

  Map<String, dynamic> _cacheRow({
    required String userCode,
    required String category,
    required String serverId,
    required String version,
    required String updatedAt,
    required String title,
    required String reportTime,
    required Map<String, dynamic> summary,
    required Map<String, dynamic> detail,
  }) {
    return {
      'cacheKey': '$userCode:$category:$serverId',
      'userCode': userCode,
      'category': category,
      'serverId': serverId,
      'version': version,
      'title': title,
      'reportTime': reportTime,
      'updatedAt': updatedAt,
      'summaryJson': jsonEncode(summary),
      'detailJson': jsonEncode(detail),
      'cachedAt': DateTime.now().toIso8601String(),
    };
  }

  Map<String, dynamic>? _decode(Object? value) {
    if (value is! String || value.isEmpty) return null;
    final decoded = jsonDecode(value);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }
}
