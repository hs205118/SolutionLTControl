import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';

class MonitorBoardReportSyncResult {
  final int uploadedReports;
  final int failedReports;
  final String? lastError;

  const MonitorBoardReportSyncResult({
    required this.uploadedReports,
    required this.failedReports,
    this.lastError,
  });

  bool get success => failedReports == 0;
}

/// 数据报告页主动上传本地采集报告的独立服务。
///
/// 修改时间：2026-07-14  修改原因：补充手动补传的数据流说明。
/// 页面点击“同步未同步数据”后，本服务从客户端 SQLite 重新入队 local/failed 报告，
/// 每 200 条调用 MonitorBoardApi。只有服务端已可靠接收批次才把本地 packet 标为 synced；
/// 因此客户端 SQLite 同时承担离线缓存与失败重试源，不等同于服务端会话 SQLite。
class MonitorBoardReportSyncService {
  static const int _batchSize = 200;

  final AppDatabase database;
  final MonitorBoardApi api;

  const MonitorBoardReportSyncService({
    required this.database,
    required this.api,
  });

  Future<MonitorBoardReportSyncResult> uploadUnsynced({
    required String userCode,
    void Function(String message)? onProgress,
  }) async {
    var uploadedReports = 0;
    var failedReports = 0;
    String? lastError;
    final configs = await database.getMonitorBoardLocalRelayConfigs(
      userCode: userCode,
    );

    for (final originalConfig in configs) {
      final config = Map<String, dynamic>.from(originalConfig);
      final configId = config['id']?.toString() ?? '';
      final name = config['name']?.toString().trim() ?? '';
      if (configId.isEmpty || name.isEmpty) continue;

      // 修改时间：2026-07-11  修改原因：报告页的“同步未同步数据”
      // 是用户主动补传入口，因此需将之前在同步关闭时保存为
      // local 的报告一并重新入队，避免按钮只能重试 failed 记录。
      await database.enqueueLocalMonitorBoardLocalRelayReportsForSync(
        configId,
      );
      final pendingReports =
          await database.getPendingMonitorBoardLocalRelayReports(configId);
      if (pendingReports.isEmpty) continue;

      onProgress?.call(name);
      try {
        final hardwareId =
            config['connectionMac']?.toString().trim().isNotEmpty == true
                ? config['connectionMac'].toString().trim()
                : configId;
        final response = await api.upsertLocalRelayInfo(
          hardwareId: hardwareId,
          name: name,
        );
        final data = (response['Data'] as Map?)?.cast<String, dynamic>();
        final activation =
            (data?['Activation'] as Map?)?.cast<String, dynamic>() ??
                const <String, dynamic>{};
        config['syncToServer'] = 1;
        config['serverDeviceId'] = data?['BusinessDeviceId']?.toString();
        config['serverActivated'] = activation['IsActive'] == true ? 1 : 0;
        config['syncBlocked'] = 0;
        config['syncBlockedReason'] = null;
        await database.upsertMonitorBoardLocalRelayConfig(config);

        if (activation['IsActive'] != true) {
          throw Exception('DEVICE_MEMBERSHIP_REQUIRED');
        }

        for (final report in pendingReports) {
          final reportId = report['id']?.toString() ?? '';
          if (reportId.isEmpty) continue;
          try {
            var uploadedPacketBatch = false;
            while (true) {
              final rows = await database
                  .getPendingMonitorBoardLocalRelayReportPackets(reportId);
              final batchRows = rows.take(_batchSize).toList();
              if (batchRows.isEmpty) break;
              await api.uploadLocalRelayData(
                hardwareId: hardwareId,
                name: name,
                reportId: reportId,
                reportName: report['reportName']?.toString() ?? name,
                packets: batchRows
                    .map((packet) => <String, String?>{
                          'PayloadHex': packet['rawPayloadHex']?.toString(),
                          'MeasuredAt': packet['measuredAt']?.toString(),
                        })
                    .toList(),
                status: 'saved',
              );
              uploadedPacketBatch = true;
              await database.markMonitorBoardLocalRelayReportPacketIdsStatus(
                reportId,
                batchRows
                    .map((packet) => packet['id']?.toString() ?? '')
                    .where((id) => id.isNotEmpty)
                    .toList(),
                'synced',
              );
            }

            // 即使报告没有数据包，也要发送一次空批次以便
            // 服务端创建报告元数据；有数据包时最后一批已携带
            // saved 状态，不再重复提交空批次。
            if (!uploadedPacketBatch) {
              await api.uploadLocalRelayData(
                hardwareId: hardwareId,
                name: name,
                reportId: reportId,
                reportName: report['reportName']?.toString() ?? name,
                packets: const [],
                status: 'saved',
              );
            }
            await database.markMonitorBoardLocalRelayReportSynced(reportId);
            uploadedReports += 1;
          } catch (error) {
            final message = _errorMessage(error);
            await database.markMonitorBoardLocalRelayReportFailed(
              reportId,
              message,
            );
            failedReports += 1;
            lastError = message;
          }
        }
      } catch (error) {
        final message = _errorMessage(error);
        lastError = message;
        for (final report in pendingReports) {
          final reportId = report['id']?.toString() ?? '';
          if (reportId.isEmpty) continue;
          await database.markMonitorBoardLocalRelayReportFailed(
            reportId,
            message,
          );
          failedReports += 1;
        }
      }
    }

    return MonitorBoardReportSyncResult(
      uploadedReports: uploadedReports,
      failedReports: failedReports,
      lastError: lastError,
    );
  }

  String _errorMessage(Object error) =>
      error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
}
