import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/platform_utils.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/presentation/collection/utils/display_utils.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/adaptive_device_grid.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/collection_shared_widgets.dart';
import 'package:solutionltcontrol/presentation/common/widgets/text_editing_controller_host.dart';
import 'package:solutionltcontrol/presentation/report/widgets/monitor_board_report_widget.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/platform_scan_widget.dart';
import 'package:solutionltcontrol/services/api/monitor_board_api.dart';
import 'package:solutionltcontrol/services/communication/generic_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/parsers/protocol_parser.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:uuid/uuid.dart';

import '../local_collection_session_policy.dart';
import '../local_collection_display.dart';
import 'monitor_board_data_card.dart';

class LocalConnectionMonitorTab extends StatefulWidget {
  final MultiCommManager multi;

  const LocalConnectionMonitorTab({super.key, required this.multi});

  @override
  State<LocalConnectionMonitorTab> createState() =>
      _LocalConnectionMonitorTabState();
}

class _LocalConnectionMonitorTabState extends State<LocalConnectionMonitorTab> {
  static const _storageKey = 'monitor_board_local_relay_configs';
  static const int _syncBatchSize = 200;
  static const int _maxSyncBackoffSeconds = 300;
  final List<_LocalRelayConfig> _configs = [];
  final ProtocolParser _parser = SimpleProtocolParser();
  StreamSubscription? _connectionSub;
  final Map<ICommManager, StreamSubscription> _managerStateSubs = {};
  final Set<ICommManager> _idleDisconnectCleanups = {};
  final Set<String> _receiveMismatchWarnings = {};
  Timer? _syncTimer;
  bool _loading = true;
  bool _syncFlushInProgress = false;
  bool _globalSyncEnabled = false;
  bool _lastObservedGlobalSyncEnabled = false;

  MonitorBoardApi get _api => MonitorBoardApi(GetIt.I<UserProvider>());
  AppDatabase get _database => GetIt.I<AppDatabase>();
  String? get _currentUserCode {
    final user = context.read<UserProvider>();
    final code = user.isLoggedIn ? user.userCode?.trim() : null;
    return code?.isEmpty == true ? null : code;
  }

  @override
  void initState() {
    super.initState();
    _loadConfigs();
    widget.multi.addListener(_handleManagerStateChanged);
    _attachManagerStateListeners();
    _connectionSub = widget.multi.connectionDataStream.listen(_handleLocalData);
    _syncTimer =
        Timer.periodic(const Duration(seconds: 3), (_) => _flushSync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observeGlobalSyncState();
  }

  void _observeGlobalSyncState() {
    final user = context.read<UserProvider>();
    final config = context.read<UserConfigProvider>();
    unawaited(() async {
      final globalSyncEnabled = user.isLoggedIn && await config.getSyncData();
      if (!mounted || globalSyncEnabled == _lastObservedGlobalSyncEnabled) {
        return;
      }
      _lastObservedGlobalSyncEnabled = globalSyncEnabled;
      await _loadConfigs();
    }());
  }

  @override
  void dispose() {
    widget.multi.removeListener(_handleManagerStateChanged);
    _connectionSub?.cancel();
    for (final subscription in _managerStateSubs.values) {
      subscription.cancel();
    }
    _managerStateSubs.clear();
    _idleDisconnectCleanups.clear();
    _receiveMismatchWarnings.clear();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _handleManagerStateChanged() {
    _attachManagerStateListeners();
    _cleanupAlreadyDisconnectedManagers();
    if (mounted) setState(() {});
  }

  void _cleanupAlreadyDisconnectedManagers() {
    if (_loading) return;
    for (final manager in widget.multi.managers.where(
      (manager) =>
          manager.usage == CommManagerUsage.monitorBoardLocal &&
          manager.status != CommStatus.connected,
    )) {
      unawaited(_handleDisconnectedLocalManager(manager));
    }
  }

  void _attachManagerStateListeners() {
    final currentManagers = widget.multi.managers.toSet();
    final removedManagers = _managerStateSubs.keys
        .where((manager) => !currentManagers.contains(manager))
        .toList();
    for (final manager in removedManagers) {
      _managerStateSubs.remove(manager)?.cancel();
    }
    for (final manager in currentManagers.where(
      (manager) =>
          manager.usage == CommManagerUsage.monitorBoardLocal &&
          manager is GenericCommManager,
    )) {
      if (_managerStateSubs.containsKey(manager)) continue;
      final genericManager = manager as GenericCommManager;
      _managerStateSubs[manager] =
          genericManager.connectionEvents.listen((event) {
        if (!event.connected) {
          unawaited(_handleDisconnectedLocalManager(manager));
        }
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _handleDisconnectedLocalManager(ICommManager manager) async {
    final configs = _configs
        .where((config) => config.connectionId == manager.connectionId)
        .toList();
    if (configs.any((config) => _hasActiveMeasurement(config, manager)) ||
        !widget.multi.managers.contains(manager) ||
        !_idleDisconnectCleanups.add(manager)) {
      return;
    }
    try {
      _setManagerReceiveStatus(
        manager,
        CommDataRecvStatus.waitStart,
        reason: 'idleDisconnectedManagerCleanup',
      );
      if (mounted) {
        setState(() {
          for (final config in configs) {
            config.connectionId = null;
            config.connectionName = null;
            config.localReceiving = false;
          }
        });
      } else {
        for (final config in configs) {
          config.connectionId = null;
          config.connectionName = null;
          config.localReceiving = false;
        }
      }
      await _saveConfigs();
      await widget.multi.removeManager(manager);
    } finally {
      _idleDisconnectCleanups.remove(manager);
    }
  }

  void _handleLocalData(dynamic event) {
    // 修改时间：2026-07-14  修改原因：标明手机端/电脑端“本地采集”专用数据入口。
    // MultiCommManager 已把蓝牙或串口字节包装为 ConnectionData。DataPipeline 对
    // monitorBoardLocal 主动跳过，因此本方法是该业务唯一的解析入口；先按 connectionId
    // 找到正在运行且已有 activeReportId 的配置，再用共用协议解析器处理半包/粘包。
    if (!mounted) return;
    final connectionId = event.connectionId as String;
    final manager = widget.multi.getManagerByConnectionId(connectionId);
    if (manager?.usage != CommManagerUsage.monitorBoardLocal) return;
    final config = _configs.cast<_LocalRelayConfig?>().firstWhere(
          (item) =>
              item?.localReceiving == true &&
              item?.activeReportId != null &&
              item?.connectionId == connectionId,
          orElse: () => null,
        );
    if (config == null) return;
    final canReceive = canAcceptLocalCollectionPacket(
      localReceiving: config.localReceiving,
      activeReportId: config.activeReportId,
      connectionMatches: config.connectionId == connectionId,
      managerConnected: manager?.status == CommStatus.connected,
      managerReceiving: manager?.recvStatus == CommDataRecvStatus.recving,
    );
    if (!canReceive) {
      final warningKey = '$connectionId:${manager?.status.name}:'
          '${manager?.recvStatus.name}';
      if (_receiveMismatchWarnings.add(warningKey)) {
        Log.w(
          '[MonitorBoardLocal] 活动配置与通信接收状态不一致，忽略数据包: '
          'config=${config.id}, deviceId=${event.deviceId}, '
          'connectionId=$connectionId, status=${manager?.status.name}, '
          'recvStatus=${manager?.recvStatus.name}, '
          'measurementStatus=${config.measurementStatus}, '
          'localReceiving=${config.localReceiving}',
        );
      }
      return;
    }
    _receiveMismatchWarnings.removeWhere(
      (key) => key.startsWith('$connectionId:'),
    );
    final packets = _parser.parseBytes(
      event.bytes as List<int>,
      connectionId: connectionId,
      deviceId: event.deviceId as String,
    );
    if (packets.isEmpty) return;
    final configProvider = context.read<DownloadConfigProvider>();
    setState(() {
      for (final data in packets) {
        // 本地采集的数据不会经过普通 DataPipeline，所以这里要手动补齐当前语言
        // 的设备/单位名称，并写回 manager.lastPacket。配置设置页随后会用
        // lastPacket.mtypeCode 推断“这个蓝牙连接对应哪个配置设备”。
        data.deviceName = configProvider.getDeviceName(
          data.mtypeCode,
          data.deviceName,
        );
        data.unitName = configProvider.getUniteName(
          data.mtypeCode,
          data.dtypeCode,
          data.unitName,
        );
        data.material = configProvider.getMaterialName(
          data.mtypeCode,
          data.dtypeCode,
          data.material,
        );
        manager?.setLastPacket(data);
        config.rememberParsedDevice(data);
        unawaited(context.read<ConfigStorageProvider>().recordObservedDevice(
              deviceCode: data.mtypeCode,
              deviceName: data.deviceName,
              unitCode: data.dtypeCode,
              unitName: data.unitName,
              source: 'monitorBoardLocal',
            ));
        final packet = _LocalRelayPacket(data);
        config.history.insert(0, packet);
        config.totalPackets = config.history.length;
        config.lastValue = _showValue(data);
        config.lastDataTime = data.timestamp;
        unawaited(_persistPacket(config, packet));
      }
    });
  }

  Future<void> _persistPacket(
    _LocalRelayConfig config,
    _LocalRelayPacket packet,
  ) async {
    // 报告归属必须在收到数据包的当下冻结。这里后续包含异步配置读取；若结束测量
    // 恰好发生在 await 期间，再读取 config.activeReportId 会把旧包归入下一次会话。
    final reportIdAtCapture = config.activeReportId;
    final syncToServerAtCapture = config.syncToServer;
    final loggedInAtCapture = context.read<UserProvider>().isLoggedIn;
    try {
      // 修改时间：2026-07-14  修改原因：解释本地 SQLite 与服务器同步队列的衔接。
      // 每个成功解析的测量包都先写客户端 SQLite，网络是否可用不影响本地留存。
      // syncStatus 只描述“以后是否/何时上传”：pending 表示已归属报告且待同步，
      // draft_pending 表示采集中但报告关系尚未最终确认；local/draft_local 表示仅本地保存。
      final userConfigProvider = context.read<UserConfigProvider>();
      bool globalSyncEnabled = _globalSyncEnabled;
      try {
        globalSyncEnabled = await userConfigProvider.getSyncData();
      } catch (_) {}
      final shouldSyncAtCapture =
          loggedInAtCapture && syncToServerAtCapture && globalSyncEnabled;
      final hasActiveReport = reportIdAtCapture?.isNotEmpty == true;
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      await _database.insertMonitorBoardLocalRelayPacketForRealtimeSync(
        packet.toDbMap(
          config.id,
          reportId: reportIdAtCapture,
          syncStatus: shouldSyncAtCapture
              ? (hasActiveReport ? 'pending' : 'draft_pending')
              : (hasActiveReport ? 'local' : 'draft_local'),
        ),
      );
      if (shouldSyncAtCapture && hasActiveReport) {
        // 修改时间：2026-07-16  修改原因：蓝牙重连后的第一批数据需要立即唤醒
        // 远程实时同步，避免完全依赖 3 秒定时器；数据库方法已同时把活动报告重新
        // 标记为 pending，因此这里触发后同步任务一定能发现刚落库的新包。
        unawaited(_flushSync());
      }
    } catch (e) {
      debugPrint('[MonitorBoardLocal] 持久化本地监听数据失败: $e');
    }
  }

  Future<void> _flushSync() async {
    // 修改时间：2026-07-14  修改原因：补充客户端 SQLite 到服务端的批量同步流程。
    // 定时任务从客户端 SQLite 读取 pending 报告和数据包，先同步逻辑设备并校验激活，
    // 再按批上传 PayloadHex/MeasuredAt。服务端确认成功后才把对应本地行改为 synced；
    // 失败则保留原数据并指数退避，避免网络抖动造成客户端原始记录丢失。
    if (_syncFlushInProgress) return;
    _syncFlushInProgress = true;
    try {
      final user = context.read<UserProvider>();
      // 必须登录且个人中心启用了"数据同步"才能同步
      if (!user.isLoggedIn) return;
      final userConfigProvider = context.read<UserConfigProvider>();
      final syncEnabled = await userConfigProvider.getSyncData();
      if (!syncEnabled) return;
      for (final config in _configs) {
        if (!config.syncToServer && !config.syncBlocked) {
          config.syncToServer = true;
          config.lastSyncError = null;
          await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
        }
        if (!config.syncToServer) continue;
        // 跳过被阻止同步的设备（如MAC已被其他账号绑定）
        if (config.syncBlocked) continue;
        final now = DateTime.now();
        final nextRetryAt = config.nextSyncRetryAt;
        if (nextRetryAt != null && now.isBefore(nextRetryAt)) {
          continue;
        }
        if (!await _syncLocalDeviceInfoIfNeeded(config)) {
          continue;
        }
        final pendingReports =
            await _database.getPendingMonitorBoardLocalRelayReports(config.id);
        if (pendingReports.isEmpty) {
          // 标记为非同步中状态
          if (config.syncing && mounted) {
            setState(() => config.syncing = false);
          }
          continue;
        }
        if (!await _ensureServerActivatedForDataSync(config)) {
          if (mounted) {
            setState(() {
              config.syncing = false;
              config.lastSyncError = null;
            });
          }
          continue;
        }
        final report = pendingReports.first;
        final reportId = report['id']?.toString() ?? '';
        final reportName = report['reportName']?.toString() ?? config.name;
        final reportIsActive = config.activeReportId == reportId;
        final uploadStatus = _uploadStatusForReport(config, reportId, report);
        final hardwareId = config.connectionMac ?? config.id;
        final packets = await _database
            .getPendingMonitorBoardLocalRelayReportPackets(reportId);
        final batchRows = packets.take(_syncBatchSize).toList();
        // 上传的是原始 11 字节帧的十六进制文本及采集时间。服务端会重新做协议校验和
        // 数值解析，不能直接信任客户端界面已经计算出的 value。
        final batch = batchRows
            .map((packet) => {
                  'PayloadHex': packet['rawPayloadHex']?.toString(),
                  'MeasuredAt': packet['measuredAt']?.toString(),
                })
            .toList();
        final batchPayloads = batchRows
            .map((packet) => packet['rawPayloadHex']?.toString() ?? '')
            .where((value) => value.isNotEmpty)
            .toList();
        final batchIds = batchRows
            .map((packet) => packet['id']?.toString() ?? '')
            .where((value) => value.isNotEmpty)
            .toList();
        if (reportId.isEmpty) continue;
        if (batch.isEmpty) {
          if (!reportIsActive ||
              uploadStatus == 'paused' ||
              uploadStatus == 'ended') {
            try {
              await _api.uploadLocalRelayData(
                hardwareId: hardwareId,
                name: config.name,
                reportId: reportId,
                reportName: reportName,
                packets: const [],
                status: uploadStatus,
              );
              if (!reportIsActive) {
                await _database.markMonitorBoardLocalRelayReportSynced(
                  reportId,
                );
              }
            } catch (e) {
              await _database.markMonitorBoardLocalRelayReportFailed(
                reportId,
                _syncErrorMessage(e),
              );
            }
          }
          continue;
        }
        // 标记同步中
        if (mounted) setState(() => config.syncing = true);
        try {
          await _api.uploadLocalRelayData(
            hardwareId: hardwareId,
            name: config.name,
            reportId: reportId,
            reportName: reportName,
            packets: batch,
            status: uploadStatus,
          );
          await _database.markMonitorBoardLocalRelayReportPacketIdsStatus(
            reportId,
            batchIds,
            'synced',
          );
          final remaining =
              await _database.getMonitorBoardLocalRelayReportPayloads(reportId);
          if (remaining.isEmpty && !reportIsActive) {
            await _database.markMonitorBoardLocalRelayReportSynced(reportId);
          }
          if (!mounted) return;
          setState(() {
            config.pendingPayloadHex.removeWhere(batchPayloads.contains);
            config.syncing = false;
            config.lastSyncError = null;
            config.syncFailureCount = 0;
            config.nextSyncRetryAt = null;
          });
          await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
          if (remaining.isNotEmpty) unawaited(_flushSync());
        } catch (e) {
          final errText = _syncErrorMessage(e);
          if (errText.contains('DEVICE_MEMBERSHIP_REQUIRED') ||
              errText.contains('DEVICE_MEMBERSHIP_EXPIRED') ||
              errText.contains('激活')) {
            config.serverActivated = false;
          }
          await _database.markMonitorBoardLocalRelayReportFailed(
            reportId,
            errText,
          );
          config.syncFailureCount += 1;
          final backoffSeconds = math.min(
            _maxSyncBackoffSeconds,
            5 * math.pow(2, config.syncFailureCount - 1).toInt(),
          );
          final retryAt = DateTime.now().add(Duration(seconds: backoffSeconds));
          Log.e(
            '[MonitorBoardLocal] 同步本地监听数据失败: config=${config.id}, batch=${batch.length}, pending=${packets.length}, retryAfter=${backoffSeconds}s',
            error: e,
          );
          if (mounted) {
            setState(() {
              config.syncing = false;
              config.nextSyncRetryAt = retryAt;
              config.lastSyncError = context
                  .read<DownloadLanguageProvider>()
                  .translate('mb.local.retry_after_seconds', {
                'error': errText,
                'seconds': backoffSeconds,
              });
            });
          }
          await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
        }
      }
    } catch (e, stackTrace) {
      Log.e('[MonitorBoardLocal] 同步任务执行失败', error: e, stackTrace: stackTrace);
    } finally {
      _syncFlushInProgress = false;
    }
  }

  String _syncErrorMessage(Object error) {
    return error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
  }

  Future<void> _ensureRealtimeReportForConfig(
    _LocalRelayConfig config,
  ) async {
    final now = DateTime.now();
    config.activeReportId ??= const Uuid().v4();
    config.activeStartedAt ??= now;
    final reportId = config.activeReportId;
    if (reportId == null || reportId.isEmpty) return;

    bool globalSyncEnabled = _globalSyncEnabled;
    try {
      globalSyncEnabled =
          await context.read<UserConfigProvider>().getSyncData();
    } catch (_) {}
    final shouldSyncToServer = config.syncToServer && globalSyncEnabled;
    final values = config.history.map((item) => item.data.dValue).toList();
    await _database.insertMonitorBoardLocalRelayReport({
      'id': reportId,
      'configId': config.id,
      'reportName': _defaultRealtimeReportName(config),
      'startedAt': config.activeStartedAt?.toIso8601String(),
      'endedAt': config.measurementStatus == 'ended'
          ? DateTime.now().toIso8601String()
          : null,
      'packetCount': values.length,
      'minValue': values.isEmpty ? null : values.reduce(math.min),
      'maxValue': values.isEmpty ? null : values.reduce(math.max),
      'avgValue': values.isEmpty
          ? null
          : values.reduce((left, right) => left + right) / values.length,
      'syncStatus': shouldSyncToServer ? 'pending' : 'local',
      'lastError': null,
      'createdAt':
          config.activeStartedAt?.toIso8601String() ?? now.toIso8601String(),
    });
    await _database.assignMonitorBoardLocalRelayDraftPacketsToReport(
      config.id,
      reportId,
    );
    if (shouldSyncToServer) {
      await _database.markMonitorBoardLocalRelayReportPacketsForSync(reportId);
    }
    await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
  }

  String _defaultRealtimeReportName(_LocalRelayConfig config) {
    final startedAt = config.activeStartedAt ?? DateTime.now();
    final name = config.name.trim().isEmpty ? 'Local' : config.name.trim();
    return '$name-${_formatDateTime(startedAt)}';
  }

  String _uploadStatusForReport(
    _LocalRelayConfig config,
    String reportId,
    Map<String, dynamic> report,
  ) {
    if (config.activeReportId == reportId) {
      final status = config.measurementStatus;
      if (status == 'running' || status == 'paused' || status == 'ended') {
        return status;
      }
      if (config.localReceiving) return 'running';
    }
    final endedAt = report['endedAt']?.toString() ?? '';
    return endedAt.isNotEmpty ? 'saved' : 'running';
  }

  Future<bool> _ensureServerActivatedForDataSync(
    _LocalRelayConfig config,
  ) async {
    if (!config.syncToServer) return false;
    if (!await _syncLocalDeviceInfoIfNeeded(config)) return false;
    try {
      await _refreshServerStateForConfig(config);
    } catch (e, stackTrace) {
      final errText = _syncErrorMessage(e);
      config.serverActivated = false;
      config.lastSyncError = errText;
      Log.e(
        '[MonitorBoardLocal] 刷新服务端激活状态失败: config=${config.id}',
        error: e,
        stackTrace: stackTrace,
      );
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      return false;
    }
    return config.serverActivated;
  }

  Future<bool> _syncLocalDeviceInfoIfNeeded(
    _LocalRelayConfig config, {
    String? name,
    bool force = false,
  }) async {
    final lang = context.read<DownloadLanguageProvider>();
    final hardwareId = config.connectionMac ?? config.id;

    // 这里的早退会直接影响“服务器同步配置失败: {error}”的展示。
    // 每个失败分支都要写入 lastSyncError，并打日志，避免 UI 只显示空错误。
    if (!config.syncToServer) {
      config.lastSyncError = lang.translate('mb.local.sync_disabled_skipped');
      Log.w(
        '[MonitorBoardLocal] 跳过同步本地连接配置: syncToServer=false, '
        'config=${config.id}, hardwareId=$hardwareId, force=$force',
      );
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      return false;
    }
    if (config.syncBlocked) {
      config.lastSyncError = config.syncBlockedReason ??
          lang.translate('mb.local.device_bound_other');
      Log.w(
        '[MonitorBoardLocal] 跳过同步本地连接配置: syncBlocked=true, '
        'config=${config.id}, hardwareId=$hardwareId, reason=${config.lastSyncError}',
      );
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      return false;
    }
    final deviceName = (name ?? config.name).trim();
    if (deviceName.isEmpty) {
      config.lastSyncError = lang.translate('mb.local.enter_device_name');
      Log.w(
        '[MonitorBoardLocal] 跳过同步本地连接配置: name empty, '
        'config=${config.id}, hardwareId=$hardwareId, force=$force',
      );
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      return false;
    }
    if (!force && (config.serverDeviceId ?? '').isNotEmpty) {
      return true;
    }
    try {
      final response = await _api.upsertLocalRelayInfo(
        hardwareId: hardwareId,
        name: deviceName,
      );
      final data = (response['Data'] as Map?)?.cast<String, dynamic>();
      final activation =
          (data?['Activation'] as Map?)?.cast<String, dynamic>() ?? const {};
      config.serverDeviceId = data?['BusinessDeviceId']?.toString();
      config.serverActivated = activation['IsActive'] == true;
      config.syncBlocked = false;
      config.syncBlockedReason = null;
      config.lastSyncError = null;
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      return true;
    } catch (e, stackTrace) {
      final errMsg = _syncErrorMessage(e);
      if (errMsg.contains('bound') ||
          errMsg.contains('绑定') ||
          errMsg.contains('冲突')) {
        config.syncBlocked = true;
        config.syncBlockedReason =
            lang.translate('mb.local.device_bound_other');
        config.syncToServer = false;
      }
      config.lastSyncError = errMsg.trim().isEmpty
          ? lang.translate('mb.local.unknown_error_check_logs')
          : errMsg;
      Log.e(
        '[MonitorBoardLocal] 同步本地连接配置失败: '
        'config=${config.id}, hardwareId=$hardwareId, name=$deviceName, '
        'force=$force, syncBlocked=${config.syncBlocked}, error=${config.lastSyncError}',
        error: e,
        stackTrace: stackTrace,
      );
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      return false;
    }
  }

  Future<void> _refreshServerStateForConfig(_LocalRelayConfig config) async {
    final user = context.read<UserProvider>();
    if (!user.isLoggedIn || (user.token ?? '').isEmpty) return;
    final data = await _api.snapshot();
    final snapshot = (data['Data'] as Map).cast<String, dynamic>();
    final devices = ((snapshot['Devices'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    final hardwareId = config.connectionMac ?? config.id;
    final serverDevice = devices.cast<Map<String, dynamic>?>().firstWhere(
          (device) =>
              device?['SourceType']?.toString() == 'local' &&
              (device?['HardwareId']?.toString() == hardwareId ||
                  device?['BusinessDeviceId']?.toString() ==
                      config.serverDeviceId),
          orElse: () => null,
        );
    if (serverDevice == null) return;
    final activation =
        (serverDevice['Activation'] as Map?)?.cast<String, dynamic>() ??
            const {};
    config.serverDeviceId = serverDevice['BusinessDeviceId']?.toString();
    config.serverActivated = activation['IsActive'] == true;
    config.name = serverDevice['Name']?.toString() ?? config.name;
    config.lastValue =
        serverDevice['ShowValue']?.toString() ?? config.lastValue;
    config.lastDataTime =
        DateTime.tryParse(serverDevice['LastDataTime']?.toString() ?? '') ??
            config.lastDataTime;
    config.totalPackets = math.max(
      config.totalPackets,
      _safeInt(serverDevice['TotalPackets'] ?? serverDevice['PacketCount']),
    );
    await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
  }

  Future<void> _loadConfigs() async {
    try {
      final configProvider = context.read<DownloadConfigProvider>();
      final globalSyncEnabled =
          await context.read<UserConfigProvider>().getSyncData();
      final rows = await _database.getMonitorBoardLocalRelayConfigs(
        userCode: _currentUserCode,
      );
      final configs = <_LocalRelayConfig>[];
      for (final row in rows) {
        final config = _LocalRelayConfig.fromDbMap(row);
        if (config.userCode == null || config.userCode!.isEmpty) {
          config.userCode = _currentUserCode;
        }
        final packetRows = await _database.getMonitorBoardLocalRelayPackets(
          config.id,
        );
        config.history
          ..clear()
          ..addAll(packetRows.map(_LocalRelayPacket.fromDbMap));
        // 修改时间：2026-07-15  修改原因：数据库历史包只保存设备码和单位码，
        // 恢复后必须立即通过当前配置包补回单位名和材料名，否则曲线会显示 U25
        // 之类的协议占位名称，并可能把同一占位名称同时误作材料。
        for (final packet in config.history) {
          _resolveLocalParsedDataLabels(configProvider, packet.data);
        }
        config.pendingPayloadHex
          ..clear()
          ..addAll(await _database.getPendingMonitorBoardLocalRelayPayloads(
            config.id,
          ));
        if ((config.lastParsedDeviceName?.trim().isEmpty ?? true) &&
            config.history.isNotEmpty) {
          final data = config.history.first.data;
          data.deviceName = configProvider.getDeviceName(
            data.mtypeCode,
            data.deviceName,
          );
          config.rememberParsedDevice(data);
          await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
        }
        if ((config.localReceiving ||
                config.measurementStatus == 'running' ||
                config.measurementStatus == 'paused') &&
            (config.activeReportId == null || config.activeReportId!.isEmpty)) {
          config.activeReportId = const Uuid().v4();
          config.activeStartedAt ??= DateTime.now();
          await _database.assignMonitorBoardLocalRelayDraftPacketsToReport(
            config.id,
            config.activeReportId!,
          );
          await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
        }
        configs.add(config);
      }

      if (configs.isEmpty) {
        configs.addAll(await _loadLegacyConfigs());
        if (configs.isNotEmpty) {
          for (final config in configs) {
            await _database
                .upsertMonitorBoardLocalRelayConfig(config.toDbMap());
          }
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove(_storageKey);
          } catch (_) {}
        }
      }

      if (globalSyncEnabled) {
        for (final config in configs) {
          if (config.syncBlocked) continue;
          if (!config.syncToServer) {
            config.syncToServer = true;
            config.lastSyncError = null;
            await _database.upsertMonitorBoardLocalRelayConfig(
              config.toDbMap(),
            );
          }
          await _database.enqueueLocalMonitorBoardLocalRelayReportsForSync(
            config.id,
          );
          config.pendingPayloadHex
            ..clear()
            ..addAll(await _database.getPendingMonitorBoardLocalRelayPayloads(
              config.id,
            ));
        }
      }

      if (!mounted) return;
      final mergedConfigs = mergeActiveLocalCollectionItems(
        currentItems: _configs,
        loadedItems: configs,
        keyOf: (config) => config.id,
        isActive: (config) => _hasActiveMeasurement(
          config,
          _managerForConfig(config),
        ),
        copyRefreshableFields: (active, loaded) {
          // 配置刷新可能来自进入个人中心后的账号配置同步。活动会话继续使用当前
          // 内存对象，只合并允许刷新的远端字段，避免旧快照覆盖实时采集状态。
          active.syncToServer = loaded.syncToServer;
          active.serverActivated = loaded.serverActivated;
          active.serverDeviceId = loaded.serverDeviceId;
          active.syncBlocked = loaded.syncBlocked;
          active.syncBlockedReason = loaded.syncBlockedReason;
        },
      );
      setState(() {
        _globalSyncEnabled = globalSyncEnabled;
        _configs
          ..clear()
          ..addAll(mergedConfigs);
        _loading = false;
      });
      await _reconcileActiveManagerStates();
      _cleanupAlreadyDisconnectedManagers();
    } catch (e) {
      debugPrint('[MonitorBoardLocal] 加载本地监听配置失败，尝试兼容旧配置: $e');
      final configs = await _loadLegacyConfigs();
      if (!mounted) return;
      setState(() {
        _globalSyncEnabled = false;
        _configs
          ..clear()
          ..addAll(configs);
        _loading = false;
      });
      _cleanupAlreadyDisconnectedManagers();
    }
  }

  Future<void> _reconcileActiveManagerStates() async {
    for (final config in _configs) {
      final manager = _managerForConfig(config);
      if (manager == null || manager.status != CommStatus.connected) continue;
      final shouldReceive = shouldRestoreLocalCollectionReceiving(
        activeReportId: config.activeReportId,
        localReceiving: config.localReceiving,
        measurementStatus: config.measurementStatus,
      );
      if (shouldReceive && manager.recvStatus != CommDataRecvStatus.recving) {
        final previous = manager.recvStatus;
        await manager.startReceivingData();
        Log.w(
          '[MonitorBoardLocal] 恢复活动会话的通信接收状态: '
          'config=${config.id}, connectionId=${manager.connectionId}, '
          'recvStatus=${previous.name} -> ${manager.recvStatus.name}',
        );
      } else if (config.measurementStatus == 'paused' &&
          manager.recvStatus == CommDataRecvStatus.recving) {
        await manager.pauseReceivingData();
      }
    }
  }

  Future<List<_LocalRelayConfig>> _loadLegacyConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    final list = raw == null ? const [] : jsonDecode(raw) as List;
    return list.map((e) {
      final config =
          _LocalRelayConfig.fromJson((e as Map).cast<String, dynamic>());
      if (config.userCode == null || config.userCode!.isEmpty) {
        config.userCode = _currentUserCode;
      }
      return config;
    }).toList();
  }

  Future<void> _saveConfigs() async {
    for (final config in _configs) {
      await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// 连接新设备：打开蓝牙扫描页面，选择设备后自动创建或更新配置
  Future<void> _connectNewDevice() async {
    final connectedManager = await Navigator.push<ICommManager>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocalRelayConnectPage(multi: widget.multi),
      ),
    );
    if (connectedManager == null || !mounted) return;
    await _handleDeviceConnection(connectedManager);
  }

  /// 处理设备连接：根据MAC查找或创建设备配置
  Future<void> _handleDeviceConnection(ICommManager manager) async {
    final lang = context.read<DownloadLanguageProvider>();
    final macAddress = manager.getDeviceId();
    final deviceShowName = manager.getShowName();

    // 查找是否已有该 MAC 的配置，存在则直接连接到对应配置。
    final existingIndex = _indexOfConfigForMac(macAddress);

    if (existingIndex >= 0) {
      // 设备已存在，更新连接信息并移到最前面
      final config = _configs[existingIndex];
      _attachManagerToConfig(config, manager);
      _configs.removeAt(existingIndex);
      _configs.insert(0, config);
      await _saveConfigs();
      if (!mounted) return;
      setState(() {});
      _snack(lang
          .translate('mb.local.connected_to')
          .replaceAll('{name}', config.name));
    } else {
      // 新设备，使用MAC作为deviceId创建配置
      final config = _LocalRelayConfig(
        id: macAddress,
        name: deviceShowName,
        syncToServer: false,
        createdAt: DateTime.now(),
        connectionId: manager.connectionId,
        connectionName: deviceShowName,
        connectionMac: macAddress,
        nameConfigured: false, // 还没有用户设置名字
        userCode: _currentUserCode,
      );
      _configs.insert(0, config);
      await _saveConfigs();
      if (!mounted) return;
      setState(() {});
      _snack(lang
          .translate('mb.local.connected_need_start')
          .replaceAll('{name}', deviceShowName));
    }
  }

  int _indexOfConfigForMac(String macAddress) {
    return _configs.indexWhere(
      (config) =>
          _sameHardwareId(config.id, macAddress) ||
          _sameHardwareId(config.connectionMac, macAddress),
    );
  }

  int _indexOfConfigForMacAndModel(
    String macAddress,
    int? modelCode, {
    _LocalRelayConfig? excluding,
  }) {
    if (modelCode == null || modelCode < 0) return -1;
    return _configs.indexWhere(
      (config) =>
          config != excluding &&
          config.lastParsedDeviceCode == modelCode &&
          (_sameHardwareId(config.id, macAddress) ||
              _sameHardwareId(config.connectionMac, macAddress)),
    );
  }

  void _attachManagerToConfig(
    _LocalRelayConfig config,
    ICommManager manager,
  ) {
    config.connectionId = manager.connectionId;
    config.connectionName = manager.getShowName();
    config.connectionMac = manager.getDeviceId();
    config.localReceiving = false;
  }

  _LocalRelayConfig _createConfigForManager(ICommManager manager) {
    final macAddress = manager.getDeviceId();
    return _LocalRelayConfig(
      id: macAddress,
      name: manager.getShowName(),
      syncToServer: false,
      createdAt: DateTime.now(),
      connectionId: manager.connectionId,
      connectionName: manager.getShowName(),
      connectionMac: macAddress,
      nameConfigured: false,
      userCode: _currentUserCode,
    );
  }

  _LocalRelayConfig _resolveConfigForConnectedManager(
    ICommManager manager, {
    _LocalRelayConfig? currentConfig,
  }) {
    final macAddress = manager.getDeviceId();
    final modelMatchedIndex = _indexOfConfigForMacAndModel(
      macAddress,
      currentConfig?.lastParsedDeviceCode ?? manager.getLastPacket()?.mtypeCode,
      excluding: currentConfig,
    );
    if (modelMatchedIndex >= 0) {
      return _configs[modelMatchedIndex];
    }

    final macMatchedIndex = _configs.indexWhere(
      (config) =>
          config != currentConfig &&
          (_sameHardwareId(config.id, macAddress) ||
              _sameHardwareId(config.connectionMac, macAddress)),
    );
    if (macMatchedIndex >= 0) {
      return _configs[macMatchedIndex];
    }

    final currentConfigMatches = currentConfig != null &&
        (_sameHardwareId(currentConfig.id, macAddress) ||
            _sameHardwareId(currentConfig.connectionMac, macAddress));
    final canBindCurrentConfig = currentConfig != null &&
        (currentConfig.connectionMac == null ||
            _usesSerialPortIdentity(currentConfig));
    if (currentConfigMatches || canBindCurrentConfig) {
      return currentConfig;
    }

    final newConfig = _createConfigForManager(manager);
    _configs.insert(0, newConfig);
    return newConfig;
  }

  String? _preferredWindowsSerialDeviceId(_LocalRelayConfig config) {
    if (!Platform.isWindows) return null;
    final connectionId = config.connectionMac?.trim();
    if (connectionId != null &&
        connectionId.isNotEmpty &&
        !_looksLikeWindowsSerialPortName(connectionId)) {
      return connectionId;
    }
    final configId = config.id.trim();
    if (configId.isNotEmpty && !_looksLikeWindowsSerialPortName(configId)) {
      return configId;
    }
    return null;
  }

  bool _usesSerialPortIdentity(_LocalRelayConfig config) {
    return _looksLikeWindowsSerialPortName(config.id) ||
        _looksLikeWindowsSerialPortName(config.connectionMac);
  }

  /// 提示用户设置设备名称
  Future<bool> _promptSetDeviceName(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    final user = context.read<UserProvider>();
    final userConfigProvider = context.read<UserConfigProvider>();
    final globalSyncEnabled = await userConfigProvider.getSyncData();
    if (!mounted) return false;
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _LocalRelayTextInputDialog(
        title: lang.translate('mb.local.set_device_name'),
        labelText: lang.translate('mb.local.device_name'),
        initialText: config.name,
        cancelText: lang.translate('common.cancel'),
        confirmText: lang.translate('common.confirm'),
        detailsBuilder: config.connectionMac == null
            ? null
            : (context) => [
                  const SizedBox(height: 8),
                  SelectableText(
                    _formatDeviceIdMacText(
                      lang,
                      config.connectionMac!,
                      connectionName: config.connectionName,
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
      ),
    );
    if (!mounted) return false;
    if (name == null) return false;

    if (name.isEmpty) {
      _snack(lang.translate('mb.local.enter_device_name'));
      return false;
    }

    config.name = name;
    config.nameConfigured = true;
    config.syncToServer = user.isLoggedIn && globalSyncEnabled;

    // 如果开启了同步，只同步设备信息；数据需要设备激活后才会上传。
    if (config.syncToServer) {
      final synced = await _syncLocalDeviceInfoIfNeeded(config, force: true);
      if (!mounted) return false;
      if (synced) {
        _snack(lang.translate('mb.local.synced_activate_on_server'));
      } else {
        _snack(config.syncBlockedReason ??
            lang
                .translate('mb.local.server_sync_create_failed')
                .replaceAll('{error}', config.lastSyncError ?? ''));
        config.syncToServer = false;
      }
    }
    await _saveConfigs();
    if (!mounted) return false;
    setState(() {});
    return true;
  }

  Future<void> _editConfig(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    final user = context.read<UserProvider>();
    final userConfigProvider = context.read<UserConfigProvider>();
    final globalSyncEnabled = await userConfigProvider.getSyncData();
    if (!mounted) return;
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _LocalRelayTextInputDialog(
        title: lang.translate('mb.local.edit_config'),
        labelText: lang.translate('mb.local.config_name'),
        initialText: config.name,
        cancelText: lang.translate('common.cancel'),
        confirmText: lang.translate('common.save'),
        autofocus: false,
        detailsBuilder: (context) => [
          const SizedBox(height: 8),
          SelectableText(lang
              .translate('mb.local.unique_id')
              .replaceAll('{id}', config.id)),
        ],
      ),
    );
    if (!mounted) return;
    if (name == null) {
      return;
    }

    if (name.isEmpty) {
      _snack(lang.translate('mb.local.enter_config_name'));
      return;
    }
    final shouldSync = user.isLoggedIn && globalSyncEnabled;
    if (shouldSync) {
      final oldName = config.name;
      final oldSyncToServer = config.syncToServer;
      config.name = name;
      // 个人中心启用同步时，先把配置状态同步到内存，
      // 否则 _syncLocalDeviceInfoIfNeeded 会因 syncToServer=false 直接早退。
      config.syncToServer = true;
      final synced =
          await _syncLocalDeviceInfoIfNeeded(config, name: name, force: true);
      if (!mounted) return;
      if (synced) {
        _snack(lang.translate('mb.local.synced_activate_on_server'));
      } else {
        config.name = oldName;
        config.syncToServer = oldSyncToServer;
        _snack(lang
            .translate('mb.local.server_sync_config_failed')
            .replaceAll('{error}', config.lastSyncError ?? ''));
        return;
      }
    }
    config.name = name;
    config.syncToServer = shouldSync;
    setState(() {});
    await _saveConfigs();
  }

  Future<void> _deleteConfig(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    final manager = _managerForConfig(config);
    if (_hasActiveMeasurement(config, manager)) {
      _snack(lang.translate('mb.local.finish_receiving_before_disconnect'));
      return;
    }
    if (manager?.status == CommStatus.connected) {
      _snack(lang.translate('mb.local.disconnect_before_delete'));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('mb.local.delete_config_title')),
        content: Text(
          lang
              .translate('mb.local.delete_config_content')
              .replaceAll('{name}', config.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(lang.translate('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(lang.translate('common.delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!mounted) return;

    setState(() => _configs.removeWhere((e) => e.id == config.id));
    await _database.deleteMonitorBoardLocalRelayConfig(config.id);
    await _saveConfigs();
  }

  Future<void> _openConnectPage(_LocalRelayConfig config) async {
    final previousManager = _managerForConfig(config);
    final beforeIds = widget.multi
        .getManagerNotDisconnect()
        .map((manager) => manager.connectionId)
        .toSet();
    final windowsSerialDeviceId = _preferredWindowsSerialDeviceId(config);
    final connectedManager = await Navigator.push<ICommManager>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocalRelayConnectPage(
          multi: widget.multi,
          windowsSerialDeviceId: windowsSerialDeviceId,
        ),
      ),
    );
    if (!mounted) return;
    final manager = connectedManager ??
        widget.multi.getManagerNotDisconnect().cast<ICommManager?>().firstWhere(
              (manager) =>
                  manager != null &&
                  manager.usage == CommManagerUsage.monitorBoardLocal &&
                  !beforeIds.contains(manager.connectionId),
              orElse: () => null,
            );
    if (manager == null) return;
    final lang = context.read<DownloadLanguageProvider>();
    if (manager.usage != CommManagerUsage.monitorBoardLocal) {
      _snack(lang.translate('mb.local.select_dedicated_device'));
      return;
    }
    try {
      final targetConfig = _resolveConfigForConnectedManager(
        manager,
        currentConfig: config,
      );
      final targetIndex = _configs.indexOf(targetConfig);
      if (targetIndex > 0) {
        _configs.removeAt(targetIndex);
        _configs.insert(0, targetConfig);
      }

      setState(() {
        _attachManagerToConfig(targetConfig, manager);
      });
      if (previousManager != null &&
          previousManager != manager &&
          previousManager.status == CommStatus.disconnectByRemote) {
        await widget.multi.removeManager(previousManager);
      }
      await _saveConfigs();
      if (!mounted) return;
      if (targetConfig != config) {
        _snack(lang.translate('mb.local.mac_config_switched'));
      }
    } catch (e) {
      if (!mounted) return;
      _snack(lang
          .translate('mb.local.connect_success_save_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _disconnectConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    if (manager == null) return;
    if (_isConfigReceiving(config, manager)) {
      final lang = context.read<DownloadLanguageProvider>();
      _snack(lang.translate('mb.local.finish_receiving_before_disconnect'));
      return;
    }
    try {
      await widget.multi.disconnectManager(manager);
      if (!mounted) return;
      setState(() {
        config.connectionId = null;
        config.connectionName = null;
        config.localReceiving = false;
      });
      await _saveConfigs();
    } catch (e) {
      if (!mounted) return;
      final lang = context.read<DownloadLanguageProvider>();
      _snack('${lang.translate('scan.disconnect_failed_prefix')}$e');
    }
  }

  bool _isConfigReceiving(_LocalRelayConfig config, ICommManager? manager) {
    return config.localReceiving ||
        config.measurementStatus == 'running' ||
        config.measurementStatus == 'paused' ||
        (config.activeReportId?.isNotEmpty == true &&
            config.measurementStatus != 'ended') ||
        manager?.recvStatus == CommDataRecvStatus.recving;
  }

  Future<void> _resumeConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    if (manager == null ||
        manager.status == CommStatus.disconnectedAfterConnected) {
      await _openConnectPage(config);
      return;
    }
    // 检查设备名称是否已配置，如果未配置则提示用户设置
    if (!config.nameConfigured) {
      final nameSet = await _promptSetDeviceName(config);
      if (!nameSet) return; // 用户取消
    }
    try {
      if (manager.status == CommStatus.disconnectByRemote) {
        await widget.multi.restartManager(manager);
      }
      config.activeReportId ??= const Uuid().v4();
      config.activeStartedAt ??= DateTime.now();
      if (config.measurementStatus == 'idle' ||
          config.measurementStatus == 'ended') {
        config.history.clear();
        config.pendingPayloadHex.clear();
        config.totalPackets = 0;
        config.lastValue = null;
        config.lastDataTime = null;
      }
      if (manager.recvStatus == CommDataRecvStatus.stopped) {
        await manager.resumeReceivingData();
      } else {
        await manager.startReceivingData();
      }
      if (!mounted) return;
      setState(() {
        config.localReceiving = true;
        config.measurementStatus = 'running';
      });
      // 修改时间：2026-07-16  修改原因：先恢复本地会话的 running 状态，再把
      // 当前报告重新写入实时同步队列。蓝牙被动断开后继续采集必须沿用原报告，
      // 同时不能让远程采集停留在断开前最后一条数据。
      await _ensureRealtimeReportForConfig(config);
      await _saveConfigs();
      unawaited(_flushSync());
    } catch (e) {
      if (!mounted) return;
      final lang = context.read<DownloadLanguageProvider>();
      _snack(lang
          .translate('mb.local.reconnect_or_start_recv_failed')
          .replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _stopConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    if (manager != null) {
      await manager.pauseReceivingData();
    }
    if (!mounted) return;
    setState(() {
      config.localReceiving = false;
      config.measurementStatus = 'paused';
    });
    await _saveConfigs();
    await _ensureRealtimeReportForConfig(config);
    unawaited(_flushSync());
  }

  Future<void> _finishConfig(_LocalRelayConfig config) async {
    final manager = _managerForConfig(config);
    // 设备端主动断开后，连接已经不存在，结束当前测量不能再要求对
    // 蓝牙执行“暂停”。否则底层操作失败会阻断保存/放弃报告流程。
    if (manager != null && manager.status == CommStatus.connected) {
      await manager.pauseReceivingData();
    }
    config.activeReportId ??= const Uuid().v4();
    config.activeStartedAt ??= DateTime.now();
    await _database.assignMonitorBoardLocalRelayDraftPacketsToReport(
      config.id,
      config.activeReportId!,
    );
    if (!mounted) return;
    setState(() {
      config.localReceiving = false;
      config.measurementStatus = 'ended';
    });
    await _saveConfigs();
    await _ensureRealtimeReportForConfig(config);
    unawaited(_flushSync());
    await _promptSaveMeasurement(config);

    if (manager != null) {
      _setManagerReceiveStatus(
        manager,
        CommDataRecvStatus.waitStart,
        reason: 'finishConfigCompleted',
      );
    }
    final measurementFinalized =
        config.activeReportId == null && config.measurementStatus == 'idle';
    final disconnected =
        manager != null && manager.status != CommStatus.connected;
    if (measurementFinalized && disconnected) {
      // 保存或确认放弃后，本次检测已经结束。远端断开的连接对象不能再
      // 用于“连接设备”，否则按钮仍会尝试重启一个失效 manager。
      config.connectionId = null;
      config.connectionName = null;
      await widget.multi.removeManager(manager);
    }
    // resetMeasurement 发生时 manager.recvStatus 还保留旧值，必须在
    // recvStatus 与失效连接都清理后再次刷新，否则“结束检测”会重新出现。
    if (mounted) setState(() {});
    await _saveConfigs();
  }

  Future<void> _promptSaveMeasurement(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    final reportId = config.activeReportId;
    if (reportId == null || reportId.isEmpty) return;
    final userConfigProvider = context.read<UserConfigProvider>();
    final result = await showDialog<({String action, String name})>(
      context: context,
      barrierDismissible: false,
      builder: (context) => TextEditingControllerHost(
        initialText: '${config.name}-${_formatDateTime(DateTime.now())}',
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('measurement.save_report')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: lang.translate('measurement.report_name'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'discard', name: controller.text),
              ),
              child: Text(lang.translate('measurement.discard')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'cancel', name: controller.text),
              ),
              child: Text(lang.translate('measurement.handle_later')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'save', name: controller.text),
              ),
              child: Text(lang.translate('common.save')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final action = result?.action;
    if (action == 'discard') {
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('measurement.confirm_discard_title')),
          content: Text(lang.translate('measurement.confirm_discard_message')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('measurement.confirm_discard')),
            ),
          ],
        ),
      );
      if (confirm == true) {
        await _discardMeasurementData(config, reportId);
        if (!mounted) return;
        setState(() => config.resetMeasurement());
        await _saveConfigs();
      }
      return;
    }
    if (action != 'save') return;
    final reportName = result!.name.trim();
    if (reportName.isEmpty) {
      _snack(lang.translate('mb_server.enter_report_name'));
      await _promptSaveMeasurement(config);
      return;
    }
    final values = config.history.map((e) => e.data.dValue).toList();
    final packetCount = values.length;
    final minValue = values.isEmpty ? null : values.reduce(math.min);
    final maxValue = values.isEmpty ? null : values.reduce(math.max);
    final avgValue =
        values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;
    final globalSyncEnabled = await userConfigProvider.getSyncData();
    if (!mounted) return;
    final shouldSyncToServer = config.syncToServer && globalSyncEnabled;
    final syncStatus = shouldSyncToServer ? 'pending' : 'local';
    await _database.insertMonitorBoardLocalRelayReport({
      'id': reportId,
      'configId': config.id,
      'reportName': reportName,
      'startedAt': config.activeStartedAt?.toIso8601String(),
      'endedAt': DateTime.now().toIso8601String(),
      'packetCount': packetCount,
      'minValue': minValue,
      'maxValue': maxValue,
      'avgValue': avgValue,
      'syncStatus': syncStatus,
      'lastError': null,
      'createdAt': DateTime.now().toIso8601String(),
    });
    if (shouldSyncToServer) {
      await _database.markMonitorBoardLocalRelayReportPacketsForSync(reportId);
    } else {
      await _database.markMonitorBoardLocalRelayReportPacketsStatus(
        reportId,
        syncStatus,
      );
    }
    if (shouldSyncToServer) {
      final pendingPayloads =
          await _database.getMonitorBoardLocalRelayReportPayloads(reportId);
      config.pendingPayloadHex
        ..clear()
        ..addAll(pendingPayloads);
      unawaited(_flushSync());
    }
    if (!mounted) return;
    setState(() => config.resetMeasurement());
    await _saveConfigs();
    _snack(lang.translate('mb_server.report_saved'));
  }

  Future<void> _discardMeasurementData(
    _LocalRelayConfig config,
    String reportId,
  ) async {
    await _discardRemoteMeasurementIfSynced(context, config, reportId);
    await _database.discardMonitorBoardLocalRelayMeasurement(
      config.id,
      reportId,
    );
  }

  ICommManager? _managerForConfig(_LocalRelayConfig config) {
    final connectionId = config.connectionId;
    if (connectionId == null || connectionId.isEmpty) return null;
    final manager = widget.multi.getManagerByConnectionId(connectionId);
    if (manager?.usage != CommManagerUsage.monitorBoardLocal) return null;
    return manager;
  }

  Future<void> _openConfig(_LocalRelayConfig config) async {
    final lang = context.read<DownloadLanguageProvider>();
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(lang.translate('measurement.reports_for', {
              'name': config.name,
            })),
          ),
          body: MonitorBoardReportWidget.localReports(
            localConfigId: config.id,
            localConfigName: config.name,
          ),
        ),
      ),
    );
    await _saveConfigs();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    context.watch<UserProvider>();
    context.watch<UserConfigProvider>();
    _observeGlobalSyncState();
    return Column(
      children: [
        if (!_loading && _configs.isNotEmpty)
          CollectionConnectEntry(
            hasConfigs: true,
            onConnect: _connectNewDevice,
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _configs.isEmpty
                  ? CollectionConnectEntry(
                      hasConfigs: false,
                      onConnect: _connectNewDevice,
                    )
                  : isDesktopGridPlatform
                      ? AdaptiveDeviceGrid<_LocalRelayConfig>(
                          items: _configs,
                          storageKey: 'local_collection',
                          keyOf: (config) => config.id,
                          cardBuilder: (context, config, index) =>
                              _LocalRelayConfigCard(
                            config: config,
                            manager: _managerForConfig(config),
                            onTap: () => _openConfig(config),
                            onConnect: () => _openConnectPage(config),
                            onDisconnect: () => _disconnectConfig(config),
                            onResume: () => _resumeConfig(config),
                            onStop: () => _stopConfig(config),
                            onFinish: () => _finishConfig(config),
                            onReports: () => _openConfig(config),
                            onEdit: () => _editConfig(config),
                            onDelete: () => _deleteConfig(config),
                            globalSyncEnabled: _globalSyncEnabled,
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _configs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final config = _configs[index];
                            return _LocalRelayConfigCard(
                              config: config,
                              manager: _managerForConfig(config),
                              onTap: () => _openConfig(config),
                              onConnect: () => _openConnectPage(config),
                              onDisconnect: () => _disconnectConfig(config),
                              onResume: () => _resumeConfig(config),
                              onStop: () => _stopConfig(config),
                              onFinish: () => _finishConfig(config),
                              onReports: () => _openConfig(config),
                              onEdit: () => _editConfig(config),
                              onDelete: () => _deleteConfig(config),
                              globalSyncEnabled: _globalSyncEnabled,
                            );
                          },
                        ),
        ),
      ],
    );
  }
}

class _LocalRelayDetailPage extends StatefulWidget {
  final _LocalRelayConfig config;
  final MultiCommManager multi;

  const _LocalRelayDetailPage({required this.config, required this.multi});

  @override
  State<_LocalRelayDetailPage> createState() => _LocalRelayDetailPageState();
}

class _LocalRelayDetailPageState extends State<_LocalRelayDetailPage> {
  String? _selectedConnectionId;
  String? _syncError;
  final Map<ICommManager, StreamSubscription> _managerStateSubs = {};

  AppDatabase get _database => GetIt.I<AppDatabase>();

  @override
  void initState() {
    super.initState();
    _selectedConnectionId = widget.config.connectionId;
    widget.multi.addListener(_handleManagerChanged);
    _attachManagerStateListeners();
  }

  @override
  void dispose() {
    widget.multi.removeListener(_handleManagerChanged);
    for (final subscription in _managerStateSubs.values) {
      subscription.cancel();
    }
    _managerStateSubs.clear();
    super.dispose();
  }

  void _handleManagerChanged() {
    _attachManagerStateListeners();
    if (mounted) setState(() {});
  }

  void _attachManagerStateListeners() {
    final currentManagers = widget.multi.managers.toSet();
    final removedManagers = _managerStateSubs.keys
        .where((manager) => !currentManagers.contains(manager))
        .toList();
    for (final manager in removedManagers) {
      _managerStateSubs.remove(manager)?.cancel();
    }
    for (final manager in currentManagers.where(
      (manager) =>
          manager.usage == CommManagerUsage.monitorBoardLocal &&
          manager is GenericCommManager,
    )) {
      if (_managerStateSubs.containsKey(manager)) continue;
      final genericManager = manager as GenericCommManager;
      _managerStateSubs[manager] = genericManager.connectionEvents.listen((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _chooseDevice(ICommManager manager) async {
    if (mounted) {
      setState(() {
        _selectedConnectionId = manager.connectionId;
        widget.config.connectionId = manager.connectionId;
        widget.config.connectionName = manager.getShowName();
        widget.config.localReceiving = false;
      });
    }
  }

  Future<void> _disconnectDevice(ICommManager? manager) async {
    if (manager == null) return;
    if (_isReceiving(manager)) {
      final lang = context.read<DownloadLanguageProvider>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              lang.translate('mb.local.finish_receiving_before_disconnect')),
        ),
      );
      return;
    }
    try {
      await widget.multi.disconnectManager(manager);
      if (mounted) {
        setState(() {
          _selectedConnectionId = null;
          widget.config.connectionId = null;
          widget.config.connectionName = null;
          widget.config.localReceiving = false;
          _syncError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        setState(() => _syncError =
            '${lang.translate('scan.disconnect_failed_prefix')}$e');
      }
    }
  }

  bool _isReceiving(ICommManager manager) {
    return widget.config.localReceiving ||
        widget.config.measurementStatus == 'running' ||
        widget.config.measurementStatus == 'paused' ||
        (widget.config.activeReportId?.isNotEmpty == true &&
            widget.config.measurementStatus != 'ended') ||
        manager.recvStatus == CommDataRecvStatus.recving;
  }

  Future<void> _pauseReceiving(ICommManager? manager) async {
    if (manager == null) return;
    await manager.pauseReceivingData();
    if (mounted) {
      setState(() {
        widget.config.localReceiving = false;
        widget.config.measurementStatus = 'paused';
      });
    }
  }

  Future<void> _resumeReceiving(ICommManager? manager) async {
    if (manager == null) return;
    try {
      if (manager.status == CommStatus.disconnectByRemote) {
        await widget.multi.restartManager(manager);
      }
      widget.config.activeReportId ??= const Uuid().v4();
      widget.config.activeStartedAt ??= DateTime.now();
      if (widget.config.measurementStatus == 'idle' ||
          widget.config.measurementStatus == 'ended') {
        widget.config.history.clear();
        widget.config.pendingPayloadHex.clear();
        widget.config.totalPackets = 0;
        widget.config.lastValue = null;
        widget.config.lastDataTime = null;
      }
      if (manager.recvStatus == CommDataRecvStatus.stopped) {
        await manager.resumeReceivingData();
      } else {
        await manager.startReceivingData();
      }
      if (mounted) {
        setState(() {
          widget.config.localReceiving = true;
          widget.config.measurementStatus = 'running';
        });
      }
      // 修改时间：2026-07-16  修改原因：详情页保留了独立的继续采集入口，
      // 它也必须把重连后的原报告恢复成 pending，否则父页面同步轮询无法发现新包。
      final reportId = widget.config.activeReportId;
      if (widget.config.syncToServer && reportId?.isNotEmpty == true) {
        await _database.requeueMonitorBoardLocalRelayReportForRealtimeSync(
          reportId!,
        );
        await _database.upsertMonitorBoardLocalRelayConfig(
          widget.config.toDbMap(),
        );
      }
    } catch (e) {
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        setState(() => _syncError = lang
            .translate('mb.local.reconnect_or_start_recv_failed')
            .replaceAll('{error}', e.toString()));
      }
    }
  }

  Future<void> _finishReceiving(ICommManager? manager) async {
    // “结束测量”是会话操作。蓝牙被设备端主动断开时，只结束本地
    // 会话并进入保存/放弃流程，不再对已断开的连接执行暂停操作。
    if (manager != null && manager.status == CommStatus.connected) {
      await manager.pauseReceivingData();
    }
    widget.config.activeReportId ??= const Uuid().v4();
    widget.config.activeStartedAt ??= DateTime.now();
    await _database.assignMonitorBoardLocalRelayDraftPacketsToReport(
      widget.config.id,
      widget.config.activeReportId!,
    );
    if (mounted) {
      setState(() {
        widget.config.localReceiving = false;
        widget.config.measurementStatus = 'ended';
      });
    }
    await _promptSaveMeasurement();
    if (manager != null) {
      _setManagerReceiveStatus(
        manager,
        CommDataRecvStatus.waitStart,
        reason: 'detailFinishCompleted',
      );
    }
    final measurementFinalized = widget.config.activeReportId == null &&
        widget.config.measurementStatus == 'idle';
    final disconnected =
        manager != null && manager.status != CommStatus.connected;
    if (measurementFinalized && disconnected) {
      widget.config.connectionId = null;
      widget.config.connectionName = null;
      _selectedConnectionId = null;
      await widget.multi.removeManager(manager);
      await _database.upsertMonitorBoardLocalRelayConfig(
        widget.config.toDbMap(),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _promptSaveMeasurement() async {
    final lang = context.read<DownloadLanguageProvider>();
    final config = widget.config;
    final reportId = config.activeReportId;
    if (reportId == null || reportId.isEmpty) return;
    final userConfigProvider = context.read<UserConfigProvider>();
    final result = await showDialog<({String action, String name})>(
      context: context,
      barrierDismissible: false,
      builder: (context) => TextEditingControllerHost(
        initialText: '${config.name}-${_formatDateTime(DateTime.now())}',
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('measurement.save_report')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: lang.translate('measurement.report_name'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'discard', name: controller.text),
              ),
              child: Text(lang.translate('measurement.discard')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'cancel', name: controller.text),
              ),
              child: Text(lang.translate('measurement.handle_later')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                (action: 'save', name: controller.text),
              ),
              child: Text(lang.translate('common.save')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final action = result?.action;
    if (action == 'discard') {
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('measurement.confirm_discard_title')),
          content: Text(lang.translate('measurement.confirm_discard_message')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(lang.translate('measurement.confirm_discard')),
            ),
          ],
        ),
      );
      if (confirm == true) {
        await _discardMeasurementData(config, reportId);
        if (mounted) setState(() => config.resetMeasurement());
        await _database.upsertMonitorBoardLocalRelayConfig(config.toDbMap());
      }
      return;
    }
    if (action != 'save') return;
    final reportName = result!.name.trim();
    if (reportName.isEmpty) return;
    final values = config.history.map((e) => e.data.dValue).toList();
    final globalSyncEnabled = await userConfigProvider.getSyncData();
    if (!mounted) return;
    final shouldSyncToServer = config.syncToServer && globalSyncEnabled;
    final syncStatus = shouldSyncToServer ? 'pending' : 'local';
    await _database.insertMonitorBoardLocalRelayReport({
      'id': reportId,
      'configId': config.id,
      'reportName': reportName,
      'startedAt': config.activeStartedAt?.toIso8601String(),
      'endedAt': DateTime.now().toIso8601String(),
      'packetCount': values.length,
      'minValue': values.isEmpty ? null : values.reduce(math.min),
      'maxValue': values.isEmpty ? null : values.reduce(math.max),
      'avgValue': values.isEmpty
          ? null
          : values.reduce((a, b) => a + b) / values.length,
      'syncStatus': syncStatus,
      'lastError': null,
      'createdAt': DateTime.now().toIso8601String(),
    });
    if (shouldSyncToServer) {
      await _database.markMonitorBoardLocalRelayReportPacketsForSync(reportId);
    } else {
      await _database.markMonitorBoardLocalRelayReportPacketsStatus(
        reportId,
        syncStatus,
      );
    }
    if (shouldSyncToServer) {
      final pendingPayloads =
          await _database.getMonitorBoardLocalRelayReportPayloads(reportId);
      config.pendingPayloadHex
        ..clear()
        ..addAll(pendingPayloads);
      if (!config.serverActivated && mounted) {
        setState(() =>
            _syncError = lang.translate('mb.local.synced_activate_on_server'));
      }
    }
    if (mounted) setState(() => config.resetMeasurement());
  }

  Future<void> _discardMeasurementData(
    _LocalRelayConfig config,
    String reportId,
  ) async {
    await _discardRemoteMeasurementIfSynced(context, config, reportId);
    await _database.discardMonitorBoardLocalRelayMeasurement(
      config.id,
      reportId,
    );
  }

  ICommManager? _resolveCurrentManager(List<ICommManager> managers) {
    if (_selectedConnectionId != null) {
      final selected =
          widget.multi.getManagerByConnectionId(_selectedConnectionId!);
      if (selected != null &&
          selected.status != CommStatus.disconnectedAfterConnected) {
        return selected;
      }
    }
    if (managers.isEmpty) return null;
    final manager = managers.first;
    WidgetsBinding.instance.addPostFrameCallback((_) => _chooseDevice(manager));
    return manager;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final user = context.watch<UserProvider>();
    final managers = widget.multi
        .getManagerNotDisconnect()
        .where((manager) => manager.usage == CommManagerUsage.monitorBoardLocal)
        .toList();
    final selectedManager = _resolveCurrentManager(managers);
    final connected = selectedManager != null &&
        selectedManager.status == CommStatus.connected;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.config.name),
        actions: [
          IconButton(
              onPressed: _showReports,
              icon: const Icon(Icons.assignment_outlined)),
          IconButton(
              onPressed: () => setState(() {}),
              icon: const Icon(Icons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => setState(() {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _LocalRelaySummaryCard(
              config: widget.config,
              selectedName: selectedManager?.getShowName(),
              connected: connected,
              receiving: widget.config.localReceiving,
              pendingCount: widget.config.pendingPayloadHex.length,
              syncing: widget.config.syncing,
              syncError: _syncError,
              canSync: user.isLoggedIn,
            ),
            const SizedBox(height: 12),
            _ConnectedDeviceCard(
              manager: selectedManager,
              hasActiveMeasurement:
                  widget.config.activeReportId?.isNotEmpty == true ||
                      widget.config.measurementStatus == 'running' ||
                      widget.config.measurementStatus == 'paused',
              onDisconnect: () => _disconnectDevice(selectedManager),
              onPause: () => _pauseReceiving(selectedManager),
              onResume: () => _resumeReceiving(selectedManager),
              onFinish: () => _finishReceiving(selectedManager),
            ),
            const SizedBox(height: 16),
            Text(lang.translate('mb.local.history_chart'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SizedBox(
              height: 220,
              child: CustomPaint(
                painter: _LocalMonitorChartPainter(
                  widget.config.history,
                  colorScheme: Theme.of(context).colorScheme,
                  gridColor: Theme.of(context).dividerColor,
                ),
                size: Size.infinite,
              ),
            ),
            const SizedBox(height: 16),
            Text(lang.translate('mb.local.history_records'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (widget.config.history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(connected
                      ? lang.translate('mb.local.connected_waiting_data')
                      : lang.translate('mb.local.not_connected')),
                ),
              )
            else
              ...widget.config.history.map((item) => ListTile(
                    dense: true,
                    title: Text(_showValue(item.data)),
                    subtitle: Text(
                      '${_formatDateTime(item.data.timestamp)}  设备码:${item.data.mtypeCode}  单位:${item.data.dtypeCode}',
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Future<void> _showReports() async {
    final lang = context.read<DownloadLanguageProvider>();
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(lang.translate('measurement.reports_for', {
              'name': widget.config.name,
            })),
          ),
          body: MonitorBoardReportWidget.localReports(
            localConfigId: widget.config.id,
            localConfigName: widget.config.name,
          ),
        ),
      ),
    );
  }
}

class _ConnectedDeviceCard extends StatelessWidget {
  final ICommManager? manager;
  final bool hasActiveMeasurement;
  final VoidCallback onDisconnect;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onFinish;

  const _ConnectedDeviceCard({
    required this.manager,
    required this.hasActiveMeasurement,
    required this.onDisconnect,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final currentManager = manager;
    final connected = currentManager?.status == CommStatus.connected;
    final isSerial = currentManager?.getDeviceType() == DeviceType.serial;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: connected ? Colors.green : Colors.grey,
                  child: Icon(
                    connected
                        ? (isSerial ? Icons.usb : Icons.bluetooth_connected)
                        : (isSerial ? Icons.usb_off : Icons.bluetooth_disabled),
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          manager?.getShowName() ??
                              lang.translate('mb.local.not_connected'),
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                          '${lang.translate('mb.local.connection_status')}: ${_commStatusText(manager?.status, lang)}'),
                      Text(
                          '${lang.translate('mb.local.recv_status')}: ${_recvStatusText(manager?.recvStatus, lang)}'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            CollectionDeviceActions(
              manager: manager,
              connected: connected,
              receiving: manager?.recvStatus == CommDataRecvStatus.recving,
              hasActiveMeasurement: hasActiveMeasurement,
              resumeLabel: manager?.recvStatus == CommDataRecvStatus.stopped,
              onConnect: onResume,
              onDisconnect: onDisconnect,
              onStartOrResume: onResume,
              onStop: onPause,
              onFinish: onFinish,
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalRelayReportsPage extends StatefulWidget {
  final _LocalRelayConfig config;

  const _LocalRelayReportsPage({required this.config});

  @override
  State<_LocalRelayReportsPage> createState() => _LocalRelayReportsPageState();
}

class _LocalRelayReportsPageState extends State<_LocalRelayReportsPage> {
  final TextEditingController _keywordCtrl = TextEditingController();
  final TextEditingController _startCtrl = TextEditingController();
  final TextEditingController _endCtrl = TextEditingController();
  bool _loading = true;
  bool _filtersExpanded = false;
  String? _error;
  List<Map<String, dynamic>> _reports = const [];

  AppDatabase get _database => GetIt.I<AppDatabase>();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _keywordCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final rows =
          await _database.getMonitorBoardLocalRelayReports(widget.config.id);
      final keyword = _keywordCtrl.text.trim();
      final start = DateTime.tryParse(_startCtrl.text);
      final end = DateTime.tryParse(_endCtrl.text)
          ?.add(const Duration(days: 1))
          .subtract(const Duration(seconds: 1));
      final filtered = rows.where((row) {
        final name = row['reportName']?.toString() ?? '';
        final endedAt = DateTime.tryParse(row['endedAt']?.toString() ?? '') ??
            DateTime.tryParse(row['createdAt']?.toString() ?? '');
        if (keyword.isNotEmpty && !name.contains(keyword)) return false;
        if (start != null && endedAt != null && endedAt.isBefore(start)) {
          return false;
        }
        if (end != null && endedAt != null && endedAt.isAfter(end)) {
          return false;
        }
        return true;
      }).toList();
      if (!mounted) return;
      setState(() {
        _reports = filtered;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(controller.text) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );
    if (selected == null) return;
    controller.text =
        '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}';
  }

  Future<void> _openReport(Map<String, dynamic> report) async {
    final reportId = report['id']?.toString() ?? '';
    final rows = await _database.getMonitorBoardLocalRelayPackets(
      widget.config.id,
      reportId: reportId,
      limit: 5000,
    );
    final packets = rows.map(_LocalRelayPacket.fromDbMap).toList();
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _LocalReportDetailPage(
          title: report['reportName']?.toString() ?? '-',
          packets: packets,
        ),
      ),
    );
  }

  Future<void> _renameReport(Map<String, dynamic> report) async {
    final lang = context.read<DownloadLanguageProvider>();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => TextEditingControllerHost(
        initialText: report['reportName']?.toString() ?? '',
        builder: (context, controller) => AlertDialog(
          title: Text(lang.translate('mb_report.edit_report')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: lang.translate('measurement.report_name'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(lang.translate('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: Text(lang.translate('common.save')),
            ),
          ],
        ),
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    await _database.insertMonitorBoardLocalRelayReport({
      ...report,
      'reportName': name,
    });
    if (!mounted) return;
    await _reload();
  }

  Future<void> _deleteReport(Map<String, dynamic> report) async {
    final lang = context.read<DownloadLanguageProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lang.translate('mb_server.delete_report_title')),
        content: Text(lang.translate('mb.local.delete_report_content')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(lang.translate('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(lang.translate('common.delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _database.deleteMonitorBoardLocalRelayReport(
      report['id']?.toString() ?? '',
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('measurement.reports_for', {
          'name': widget.config.name,
        })),
        actions: [
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _buildFilters(),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    lang.translate('measurement.report_list'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  lang.translate('common.total_items', {
                    'count': _reports.length,
                  }),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!_loading && _reports.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child:
                      Text(lang.translate('mb_server.no_measurement_reports')),
                ),
              )
            else
              ..._reports.map(_buildReportTile),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters() {
    final lang = context.read<DownloadLanguageProvider>();
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.filter_list),
            title: Text(lang.translate('report.query_conditions')),
            trailing: Icon(
              _filtersExpanded
                  ? Icons.keyboard_arrow_up
                  : Icons.keyboard_arrow_down,
            ),
            onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
          ),
          if (_filtersExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _startCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.date_range),
                            labelText: lang.translate('report.start_time'),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onTap: () => _pickDate(_startCtrl),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _endCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.event_available),
                            labelText: lang.translate('report.end_time'),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onTap: () => _pickDate(_endCtrl),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _keywordCtrl,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: lang.translate('measurement.report_name'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _reload(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _keywordCtrl.clear();
                            _startCtrl.clear();
                            _endCtrl.clear();
                            _reload();
                          },
                          icon: const Icon(Icons.clear),
                          label: Text(lang.translate('common.clear')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.search),
                          label: Text(lang.translate('report.search')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReportTile(Map<String, dynamic> report) {
    final lang = context.read<DownloadLanguageProvider>();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.description_outlined),
        title: Text(report['reportName']?.toString() ?? '-'),
        subtitle: Text(
          '${lang.translate('measurement.record_count', {
                'count': report['packetCount'] ?? 0
              })}  '
          '${lang.translate('measurement.status', {
                'status': report['syncStatus'] ?? '-'
              })}\n'
          '${_formatDateTime(DateTime.tryParse(report['endedAt']?.toString() ?? ''))}',
        ),
        isThreeLine: true,
        onTap: () => _openReport(report),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') _renameReport(report);
            if (value == 'delete') _deleteReport(report);
            if (value == 'open') _openReport(report);
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'open',
              child: Text(lang.translate('common.view')),
            ),
            PopupMenuItem(
              value: 'edit',
              child: Text(lang.translate('common.edit')),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Text(lang.translate('common.delete')),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalRelayTextInputDialog extends StatefulWidget {
  final String title;
  final String labelText;
  final String initialText;
  final String cancelText;
  final String confirmText;
  final bool autofocus;
  final List<Widget> Function(BuildContext context)? detailsBuilder;

  const _LocalRelayTextInputDialog({
    required this.title,
    required this.labelText,
    required this.initialText,
    required this.cancelText,
    required this.confirmText,
    this.autofocus = true,
    this.detailsBuilder,
  });

  @override
  State<_LocalRelayTextInputDialog> createState() =>
      _LocalRelayTextInputDialogState();
}

class _LocalRelayTextInputDialogState
    extends State<_LocalRelayTextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.detailsBuilder?.call(context) ?? const <Widget>[];
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: widget.autofocus,
              decoration: InputDecoration(labelText: widget.labelText),
            ),
            ...details,
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.cancelText),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(widget.confirmText),
        ),
      ],
    );
  }
}

class _LocalReportDetailPage extends StatelessWidget {
  final String title;
  final List<_LocalRelayPacket> packets;

  const _LocalReportDetailPage({
    required this.title,
    required this.packets,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final values = packets.map((e) => e.data.dValue).toList();
    final minValue = values.isEmpty ? '-' : values.reduce(math.min).toString();
    final maxValue = values.isEmpty ? '-' : values.reduce(math.max).toString();
    final avgValue = values.isEmpty
        ? '-'
        : (values.reduce((a, b) => a + b) / values.length).toStringAsFixed(2);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            onPressed: () => _exportCsv(context),
            icon: const Icon(Icons.download),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _MetricGrid(
            items: [
              _MetricItem(lang.translate('measurement.metric.count'),
                  '${packets.length}',
                  emphasized: true),
              _MetricItem(lang.translate('measurement.metric.max'), maxValue),
              _MetricItem(lang.translate('measurement.metric.min'), minValue),
              _MetricItem(
                  lang.translate('measurement.metric.average'), avgValue),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 260,
            child: CustomPaint(
              painter: _LocalMonitorChartPainter(
                packets,
                colorScheme: Theme.of(context).colorScheme,
                gridColor: Theme.of(context).dividerColor,
              ),
              size: Size.infinite,
            ),
          ),
          const SizedBox(height: 16),
          ...packets.map(
            (item) => ListTile(
              dense: true,
              title: Text(_showValue(item.data)),
              subtitle: Text(
                '${_formatDateTime(item.data.timestamp)}  设备码:${item.data.mtypeCode}  单位:${item.data.dtypeCode}',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCsv(BuildContext context) async {
    String cell(String value) {
      final escaped = value.replaceAll('"', '""');
      return '"$escaped"';
    }

    final lang = context.read<DownloadLanguageProvider>();
    final buffer = StringBuffer()
      ..writeln(lang.translate('measurement.csv_header'));
    for (var i = 0; i < packets.length; i++) {
      final item = packets[i];
      buffer.writeln([
        '${i + 1}',
        cell(title),
        cell(_formatDateTime(item.data.timestamp)),
        cell(_showValue(item.data)),
        '${item.data.dValue}',
        '${item.data.mtypeCode}',
        '${item.data.dtypeCode}',
      ].join(','));
    }
    final dir = await getTemporaryDirectory();
    final safeName = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}/$safeName.csv');
    await file.writeAsString('\uFEFF${buffer.toString()}');
    if (!context.mounted) return;
    await ShareUtils.shareXFiles(
      context,
      [XFile(file.path)],
      subject: title,
      text: title,
    );
  }
}

class _LocalRelayConnectPage extends StatelessWidget {
  final MultiCommManager multi;
  final String? windowsSerialDeviceId;

  const _LocalRelayConnectPage({
    required this.multi,
    this.windowsSerialDeviceId,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('mb.local.connect_collect_device')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(lang.translate('common.ok')),
          ),
        ],
      ),
      body: PlatformScanWidget(
        multi: multi,
        showConnectedDevices: true,
        managerUsage: CommManagerUsage.monitorBoardLocal,
        onConnected: (manager) => Navigator.pop(context, manager),
        windowsSerialDeviceId: windowsSerialDeviceId,
      ),
    );
  }
}

class _LocalRelayConfigCard extends StatelessWidget {
  final _LocalRelayConfig config;
  final ICommManager? manager;
  final VoidCallback onTap;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final VoidCallback onFinish;
  final VoidCallback onReports;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool globalSyncEnabled;

  const _LocalRelayConfigCard({
    required this.config,
    required this.manager,
    required this.onTap,
    required this.onConnect,
    required this.onDisconnect,
    required this.onResume,
    required this.onStop,
    required this.onFinish,
    required this.onReports,
    required this.onEdit,
    required this.onDelete,
    required this.globalSyncEnabled,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final online = manager?.status == CommStatus.connected;
    final parsedDeviceName =
        _localConfigParsedDeviceName(context, config, manager);
    final parsedData = _localConfigParsedData(context, config);
    final latestData = parsedData.isEmpty ? null : parsedData.last;
    return MonitorBoardDataCard(
      id: 'local_${config.id}',
      title: config.name,
      subtitle: parsedDeviceName.isEmpty ? null : parsedDeviceName,
      online: online,
      receiving: config.localReceiving,
      realtimeValueText: config.lastValue,
      realtimeValue: latestData?.dValue,
      realtimeDeviceCode: latestData?.mtypeCode,
      data: parsedData,
      stats: _localConfigStats(config),
      // 修改时间：2026-07-15  修改原因：本地采集卡片已经持有当前会话的完整
      // history，无需再缓存一份异步历史。移除重复缓存后，新测量清空 history
      // 会立即清空曲线，不会再把上一会话数据与新数据合并追加。
      onTap: onTap,
      trailing: PopupMenuButton<String>(
        tooltip: lang.translate('mb.local.config_operations'),
        onSelected: (value) {
          if (value == 'report') onReports();
          if (value == 'edit') onEdit();
          if (value == 'delete') onDelete();
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'report',
            child: Text(lang.translate('mb_server.measurement_reports')),
          ),
          PopupMenuItem(
            value: 'edit',
            child: Text(lang.translate('mb.local.edit_config_menu')),
          ),
          PopupMenuItem(
            value: 'delete',
            child: Text(lang.translate('mb.local.delete_config_menu')),
          ),
        ],
      ),
      statusBanner: config.syncToServer
          ? _buildSyncIndicator(config, lang, globalSyncEnabled)
          : null,
      actions: CollectionDeviceActions(
        manager: manager,
        connected: online,
        receiving: config.localReceiving,
        // 活动测量属于配置本身，不依赖 manager 是否仍留在连接列表中。
        // 因此设备主动断开、甚至连接对象暂时不可用时，仍保留“结束”。
        hasActiveMeasurement: _hasActiveMeasurement(config, manager),
        resumeLabel: config.measurementStatus == 'paused',
        onConnect:
            manager == null || manager?.status == CommStatus.disconnectByRemote
                ? onConnect
                : onResume,
        onDisconnect: onDisconnect,
        onStartOrResume: onResume,
        onStop: onStop,
        onFinish: onFinish,
      ),
      footer: _formatBluetoothFooter(
        name: manager?.getDeviceName() ??
            manager?.getShowName() ??
            config.connectionName,
        id: manager?.getDeviceId() ?? config.connectionMac ?? config.id,
        manager: manager,
      ),
    );
  }

  /// 构建同步状态指示器（需求1：可视化同步状态）
  Widget _buildSyncIndicator(
    _LocalRelayConfig config,
    DownloadLanguageProvider lang,
    bool globalSyncEnabled,
  ) {
    if (!globalSyncEnabled) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sync_disabled, size: 16, color: Colors.orange),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                '个人中心未启用数据同步，不会同步配置和数据',
                style: TextStyle(color: Colors.orange, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    if (config.syncing) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              lang
                  .translate('mb.local.syncing_with_count')
                  .replaceAll('{count}', '${config.pendingPayloadHex.length}'),
              style: const TextStyle(color: Colors.blue, fontSize: 12),
            ),
          ],
        ),
      );
    }
    if (config.lastSyncError != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sync_problem, size: 16, color: Colors.red),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                lang.translate('mb.local.sync_failed'),
                style: const TextStyle(color: Colors.red, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    if (!config.serverActivated) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_clock, size: 16, color: Colors.orange),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                '配置已同步，请到服务器激活',
                style: TextStyle(color: Colors.orange, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    if (config.pendingPayloadHex.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_upload_outlined,
                size: 16, color: Colors.orange),
            const SizedBox(width: 8),
            Text(
              lang
                  .translate('mb.local.pending_sync_items')
                  .replaceAll('{count}', '${config.pendingPayloadHex.length}'),
              style: const TextStyle(color: Colors.orange, fontSize: 12),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_done, size: 16, color: Colors.green),
          const SizedBox(width: 8),
          Text(
            lang.translate('mb.local.synced'),
            style: const TextStyle(color: Colors.green, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _LocalRelaySummaryCard extends StatelessWidget {
  final _LocalRelayConfig config;
  final String? selectedName;
  final bool connected;
  final bool receiving;
  final int pendingCount;
  final bool syncing;
  final String? syncError;
  final bool canSync;

  const _LocalRelaySummaryCard({
    required this.config,
    required this.selectedName,
    required this.connected,
    required this.receiving,
    required this.pendingCount,
    required this.syncing,
    required this.syncError,
    required this.canSync,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(lang.translate('mb.local.realtime_data'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _MetricGrid(
              items: [
                _MetricItem(lang.translate('mb.local.current_value'),
                    config.lastValue ?? '-',
                    emphasized: true),
                _MetricItem(lang.translate('mb.local.total_packets'),
                    '${config.totalPackets}',
                    emphasized: true),
                _MetricItem(
                    lang.translate('mb.local.online_status'),
                    connected
                        ? lang.translate('mb.local.online')
                        : lang.translate('mb.local.offline')),
                _MetricItem(
                    lang.translate('mb.local.receiving_status'),
                    receiving
                        ? lang.translate('recv_status.receiving')
                        : lang.translate('recv_status.paused')),
                _MetricItem(lang.translate('mb.local.sync_server_label'),
                    _syncStatusText(config, lang)),
                _MetricItem(lang.translate('mb.local.pending_sync_count'),
                    '$pendingCount'),
                _MetricItem(lang.translate('mb.local.last_data_time'),
                    _formatDateTime(config.lastDataTime),
                    compact: true),
                _MetricItem(lang.translate('mb.local.current_collect_device'),
                    selectedName ?? lang.translate('mb.local.not_selected')),
              ],
            ),
            const SizedBox(height: 8),
            Text(lang
                .translate('mb.local.local_config_id')
                .replaceAll('{id}', config.id)),
            if (config.syncToServer && syncing)
              Text(lang.translate('mb.local.sync_status_syncing'),
                  style: const TextStyle(color: Colors.blue)),
            if (config.syncToServer && !syncing && pendingCount > 0)
              Text(
                  lang
                      .translate('mb.local.pending_sync_count_label')
                      .replaceAll('{count}', '$pendingCount'),
                  style: const TextStyle(color: Colors.orange)),
            if (config.syncToServer && !canSync)
              Text(lang.translate('mb.local.not_logged_no_submit'),
                  style: const TextStyle(color: Colors.orange)),
            if (syncError != null)
              Text(syncError!, style: const TextStyle(color: Colors.red)),
            if (config.lastSyncError != null && syncError == null)
              Text(
                  lang
                      .translate('mb.local.sync_error')
                      .replaceAll('{error}', config.lastSyncError ?? ''),
                  style: const TextStyle(color: Colors.red, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _LocalRelayConfig {
  final String id;
  String name;
  bool syncToServer;
  final DateTime createdAt;
  int totalPackets;
  String? lastValue;
  DateTime? lastDataTime;
  String? connectionId;
  String? connectionName;
  int? lastParsedDeviceCode;
  String? lastParsedDeviceName;
  bool localReceiving;

  /// 设备名称是否已由用户手动配置
  bool nameConfigured;

  /// 是否正在执行服务器同步（用于UI状态指示）
  bool syncing;

  /// 最后一次同步失败的错误信息
  String? lastSyncError;

  /// 连续同步失败次数（运行期状态，用于指数退避）
  int syncFailureCount;

  /// 下次允许自动重试的时间（运行期状态）
  DateTime? nextSyncRetryAt;

  /// 同步被服务器阻止（如MAC已被其他账号绑定）
  bool syncBlocked;

  /// 同步被阻止的原因说明
  String? syncBlockedReason;

  /// 蓝牙连接时使用的设备MAC地址（作为设备唯一标识）
  String? connectionMac;
  String? serverDeviceId;
  String? userCode;
  bool serverActivated;
  String measurementStatus = 'idle';
  String? activeReportId;
  DateTime? activeStartedAt;
  final List<_LocalRelayPacket> history;
  final List<String> pendingPayloadHex;

  _LocalRelayConfig({
    required this.id,
    required this.name,
    required this.syncToServer,
    required this.createdAt,
    this.totalPackets = 0,
    this.lastValue,
    this.lastDataTime,
    this.connectionId,
    this.connectionName,
    this.lastParsedDeviceCode,
    this.lastParsedDeviceName,
    this.localReceiving = false,
    this.nameConfigured = true,
    this.syncBlocked = false,
    this.syncBlockedReason,
    this.connectionMac,
    this.serverDeviceId,
    this.userCode,
    this.serverActivated = false,
    this.measurementStatus = 'idle',
    this.activeReportId,
    this.activeStartedAt,
    List<_LocalRelayPacket>? history,
    List<String>? pendingPayloadHex,
  })  : syncing = false,
        lastSyncError = null,
        syncFailureCount = 0,
        nextSyncRetryAt = null,
        history = history ?? [],
        pendingPayloadHex = pendingPayloadHex ?? [];

  void resetMeasurement() {
    measurementStatus = 'idle';
    localReceiving = false;
    activeReportId = null;
    activeStartedAt = null;
    history.clear();
    pendingPayloadHex.clear();
    totalPackets = 0;
    lastValue = null;
    lastDataTime = null;
  }

  void rememberParsedDevice(ParsedData data) {
    final parsedName = data.deviceName.trim();
    if (data.mtypeCode < 0 || parsedName.isEmpty) return;
    lastParsedDeviceCode = data.mtypeCode;
    lastParsedDeviceName = parsedName;
  }

  factory _LocalRelayConfig.fromDbMap(Map<String, dynamic> map) {
    return _LocalRelayConfig(
      id: map['id']?.toString() ?? 'local-relay-${const Uuid().v4()}',
      name: map['name']?.toString() ?? '本地中转',
      syncToServer: map['syncToServer'] == 1 || map['syncToServer'] == true,
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      totalPackets: _safeInt(map['totalPackets']),
      lastValue: map['lastValue']?.toString(),
      lastDataTime: DateTime.tryParse(map['lastDataTime']?.toString() ?? ''),
      connectionId: map['connectionId']?.toString(),
      connectionName: map['connectionName']?.toString(),
      lastParsedDeviceCode: _nullableInt(map['lastParsedDeviceCode']),
      lastParsedDeviceName: map['lastParsedDeviceName']?.toString(),
      localReceiving:
          map['localReceiving'] == 1 || map['localReceiving'] == true,
      nameConfigured: map['nameConfigured'] == 1 ||
          map['nameConfigured'] == true ||
          map['nameConfigured'] == null,
      syncBlocked: map['syncBlocked'] == 1 || map['syncBlocked'] == true,
      syncBlockedReason: map['syncBlockedReason']?.toString(),
      connectionMac: map['connectionMac']?.toString(),
      serverDeviceId: map['serverDeviceId']?.toString(),
      userCode: map['userCode']?.toString(),
      serverActivated:
          map['serverActivated'] == 1 || map['serverActivated'] == true,
      measurementStatus: map['measurementStatus']?.toString() ?? 'idle',
      activeReportId: map['activeReportId']?.toString(),
      activeStartedAt:
          DateTime.tryParse(map['activeStartedAt']?.toString() ?? ''),
    );
  }

  factory _LocalRelayConfig.fromJson(Map<String, dynamic> json) {
    return _LocalRelayConfig(
      id: json['id'] as String,
      name: json['name'] as String? ?? '本地中转',
      syncToServer: json['syncToServer'] == true,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      totalPackets: json['totalPackets'] as int? ?? 0,
      lastValue: json['lastValue'] as String?,
      lastDataTime: DateTime.tryParse(json['lastDataTime']?.toString() ?? ''),
      connectionId: json['connectionId'] as String?,
      connectionName: json['connectionName'] as String?,
      lastParsedDeviceCode: _nullableInt(json['lastParsedDeviceCode']),
      lastParsedDeviceName: json['lastParsedDeviceName'] as String?,
      localReceiving: json['localReceiving'] == true,
      nameConfigured: json['nameConfigured'] ?? true,
      syncBlocked: json['syncBlocked'] ?? false,
      syncBlockedReason: json['syncBlockedReason'] as String?,
      connectionMac: json['connectionMac'] as String?,
      serverDeviceId: json['serverDeviceId'] as String?,
      userCode: json['userCode'] as String?,
      serverActivated: json['serverActivated'] == true,
      measurementStatus: json['measurementStatus'] as String? ?? 'idle',
      activeReportId: json['activeReportId'] as String?,
      activeStartedAt:
          DateTime.tryParse(json['activeStartedAt']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'syncToServer': syncToServer,
        'createdAt': createdAt.toIso8601String(),
        'totalPackets': totalPackets,
        'lastValue': lastValue,
        'lastDataTime': lastDataTime?.toIso8601String(),
        'connectionId': connectionId,
        'connectionName': connectionName,
        'lastParsedDeviceCode': lastParsedDeviceCode,
        'lastParsedDeviceName': lastParsedDeviceName,
        'localReceiving': localReceiving,
        'nameConfigured': nameConfigured,
        'syncBlocked': syncBlocked,
        'syncBlockedReason': syncBlockedReason,
        'connectionMac': connectionMac,
        'serverDeviceId': serverDeviceId,
        'userCode': userCode,
        'serverActivated': serverActivated,
        'measurementStatus': measurementStatus,
        'activeReportId': activeReportId,
        'activeStartedAt': activeStartedAt?.toIso8601String(),
      };
  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'serverDeviceId': serverDeviceId,
        'syncToServer': syncToServer ? 1 : 0,
        'createdAt': createdAt.toIso8601String(),
        'connectionName': connectionName,
        'relayType': connectionMac != null ? 'ble_direct' : 'local_virtual',
        'totalPackets': totalPackets,
        'lastValue': lastValue,
        'lastDataTime': lastDataTime?.toIso8601String(),
        'connectionId': connectionId,
        'lastParsedDeviceCode': lastParsedDeviceCode,
        'lastParsedDeviceName': lastParsedDeviceName,
        'localReceiving': localReceiving ? 1 : 0,
        'nameConfigured': nameConfigured ? 1 : 0,
        'syncBlocked': syncBlocked ? 1 : 0,
        'syncBlockedReason': syncBlockedReason,
        'connectionMac': connectionMac,
        'serverActivated': serverActivated ? 1 : 0,
        'userCode': userCode,
        'deviceScope': 'local',
        'measurementStatus': measurementStatus,
        'activeReportId': activeReportId,
        'activeStartedAt': activeStartedAt?.toIso8601String(),
      };
}

class _MetricItem {
  final String label;
  final String value;
  final bool emphasized;
  final bool compact;

  const _MetricItem(
    this.label,
    this.value, {
    this.emphasized = false,
    this.compact = false,
  });
}

class _MetricGrid extends StatelessWidget {
  final List<_MetricItem> items;

  const _MetricGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 520 ? 3 : 2;
        const spacing = 8.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map(
                (item) => SizedBox(
                  width: itemWidth,
                  child: Container(
                    height: 64,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            colorScheme.outlineVariant.withValues(alpha: 0.8),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.value,
                          maxLines: item.compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: (item.compact
                                  ? Theme.of(context).textTheme.bodySmall
                                  : Theme.of(context).textTheme.bodyMedium)
                              ?.copyWith(
                            fontSize: item.compact ? 11 : null,
                            fontWeight: item.emphasized
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _LocalRelayPacket {
  final ParsedData data;
  final String? storedPayloadHex;
  final String? reportId;

  _LocalRelayPacket(this.data, {this.storedPayloadHex, this.reportId});

  factory _LocalRelayPacket.fromDbMap(Map<String, dynamic> map) {
    final measuredAt = DateTime.tryParse(map['measuredAt']?.toString() ?? '') ??
        DateTime.now();
    final parsedValue = _safeDouble(map['parsedValue']);
    final decimalPlaces = _safeInt(map['decimalPlaces']);
    final data = ParsedData(
      deviceId: '',
      connectionId: '',
      mtypeCode: _safeInt(map['deviceCode']),
      dtypeCode: _safeInt(map['unitCode']),
      dValue: parsedValue,
      strValue: map['showValue']?.toString() ??
          parsedValue.toStringAsFixed(decimalPlaces),
      nDecimalPlaces: decimalPlaces,
      timestamp: measuredAt,
    );
    return _LocalRelayPacket(
      data,
      storedPayloadHex: map['rawPayloadHex']?.toString(),
      reportId: map['reportId']?.toString(),
    );
  }

  Map<String, dynamic> toDbMap(
    String configId, {
    String? reportId,
    String syncStatus = 'draft',
  }) =>
      {
        'id':
            '${configId}_${payloadHex}_${data.timestamp.microsecondsSinceEpoch}',
        'configId': configId,
        'rawPayloadHex': payloadHex,
        'parsedValue': data.dValue,
        'showValue': _showValue(data),
        'deviceCode': data.mtypeCode,
        'unitCode': data.dtypeCode,
        'decimalPlaces': data.nDecimalPlaces,
        'measuredAt': data.timestamp.toIso8601String(),
        'syncStatus': syncStatus,
        'retryCount': 0,
        'lastError': null,
        'reportId': reportId ?? this.reportId,
      };

  String get payloadHex {
    if (storedPayloadHex != null && storedPayloadHex!.isNotEmpty) {
      return storedPayloadHex!;
    }
    final value = (data.dValue * _pow10(data.nDecimalPlaces)).round();
    final digits = value.toString().padLeft(5, '0');
    final bytes = <int>[
      0x10,
      0x08,
      data.mtypeCode,
      data.dtypeCode,
      ...digits.split('').map((e) => e == '0' ? 0x0A : int.parse(e)),
      data.nDecimalPlaces,
    ];
    final checksum =
        bytes.skip(1).fold<int>(0, (sum, byte) => (sum + byte) & 0xFF);
    bytes.add(checksum);
    return bytes
        .map((e) => e.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
  }
}

class _LocalMonitorChartPainter extends CustomPainter {
  final List<_LocalRelayPacket> packets;
  final ColorScheme colorScheme;
  final Color gridColor;

  _LocalMonitorChartPainter(
    List<_LocalRelayPacket> packets, {
    required this.colorScheme,
    required this.gridColor,
  }) : packets = List.unmodifiable(packets);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = colorScheme.surface;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      bg,
    );
    final points = packets.reversed.take(200).toList();
    final values = points.map((p) => p.data.dValue).toList();
    if (values.isEmpty) return;

    const leftPadding = 60.0;
    const rightPadding = 20.0;
    const topPadding = 20.0;
    const bottomPadding = 24.0;
    final drawRect = Rect.fromLTWH(
      leftPadding,
      topPadding,
      math.max(1, size.width - leftPadding - rightPadding),
      math.max(1, size.height - topPadding - bottomPadding),
    );

    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    var range = maxValue - minValue;
    if (range == 0) range = 1;
    final padding = range * 0.1;
    final paddedMin = minValue - padding;
    final paddedRange = (maxValue + padding) - paddedMin;

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;
    for (var i = 0; i <= 10; i++) {
      final y = drawRect.top + (i / 10) * drawRect.height;
      canvas.drawLine(
        Offset(drawRect.left, y),
        Offset(drawRect.right, y),
        grid,
      );
    }
    for (var i = 0; i <= 8; i++) {
      final x = drawRect.left + (i / 8) * drawRect.width;
      canvas.drawLine(
        Offset(x, drawRect.top),
        Offset(x, drawRect.bottom),
        grid,
      );
    }

    final decimalPlaces = points.isEmpty
        ? 1
        : points.last.data.nDecimalPlaces.clamp(0, 6).toInt();
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i <= 10; i++) {
      final value = paddedMin + (paddedRange * (10 - i) / 10);
      final y = drawRect.top + (i / 10) * drawRect.height;
      textPainter.text = TextSpan(
        text: value.toStringAsFixed(decimalPlaces),
        style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 11),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(
          drawRect.left - textPainter.width - 10,
          y - textPainter.height / 2,
        ),
      );
    }

    if (values.length == 1) {
      canvas.drawCircle(
        drawRect.center,
        4,
        Paint()..color = colorScheme.secondary,
      );
      return;
    }

    final path = Path();
    final fillPath = Path();
    for (var i = 0; i < values.length; i++) {
      final x = drawRect.left + drawRect.width * i / (values.length - 1);
      final y = drawRect.bottom -
          ((values[i] - paddedMin) / paddedRange * drawRect.height);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, drawRect.bottom);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(drawRect.right, drawRect.bottom);
    fillPath.close();

    canvas.save();
    canvas.clipRect(drawRect);
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            colorScheme.primary.withValues(alpha: 0.3),
            Colors.transparent,
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(drawRect),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = colorScheme.primary
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
    final pointPaint = Paint()
      ..color = colorScheme.secondary
      ..style = PaintingStyle.fill;
    for (var i = 0; i < values.length; i++) {
      final x = drawRect.left + drawRect.width * i / (values.length - 1);
      final y = drawRect.bottom -
          ((values[i] - paddedMin) / paddedRange * drawRect.height);
      canvas.drawCircle(Offset(x, y), 3, pointPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LocalMonitorChartPainter oldDelegate) =>
      oldDelegate.packets != packets ||
      oldDelegate.colorScheme != colorScheme ||
      oldDelegate.gridColor != gridColor;
}

String _localConfigParsedDeviceName(
  BuildContext context,
  _LocalRelayConfig config,
  ICommManager? manager,
) {
  final lastPacket = manager?.getLastPacket() ??
      (config.history.isNotEmpty ? config.history.first.data : null);
  final configProvider = context.read<DownloadConfigProvider>();

  if (lastPacket != null) {
    final parsedName = configProvider
        .getDeviceName(lastPacket.mtypeCode, lastPacket.deviceName)
        .trim();
    if (parsedName.isNotEmpty && parsedName != config.name) {
      return parsedName;
    }
  }

  final cachedName = config.lastParsedDeviceName?.trim() ?? '';
  if (cachedName.isNotEmpty && cachedName != config.name) {
    return cachedName;
  }

  final deviceCode = lastPacket?.mtypeCode ?? config.lastParsedDeviceCode;
  if (deviceCode != null) {
    for (final observed
        in context.read<ConfigStorageProvider>().observedDeviceConfigs) {
      if (observed.deviceCode != deviceCode) continue;
      final observedName = observed.deviceName.trim();
      if (observedName.isNotEmpty && observedName != config.name) {
        return observedName;
      }
    }
  }
  return '';
}

String _showValue(ParsedData data) {
  final unitText = formatUnitMaterial(data.unitName, data.material);
  final unit = unitText.isEmpty ? '' : ' $unitText';
  return '${data.strValue}$unit';
}

List<ParsedData> _localConfigParsedData(
  BuildContext context,
  _LocalRelayConfig config,
) {
  final configProvider = context.read<DownloadConfigProvider>();
  return config.history.reversed
      .map((packet) =>
          _decorateLocalParsedData(configProvider, config, packet.data))
      .toList();
}

ParsedData _decorateLocalParsedData(
  DownloadConfigProvider configProvider,
  _LocalRelayConfig config,
  ParsedData data,
) {
  data.deviceId = config.connectionMac ?? config.id;
  data.connectionId = config.connectionId ?? 'local_${config.id}';
  data.deviceName = config.name;
  data.showName = config.name;
  _resolveLocalParsedDataLabels(configProvider, data);
  data.deviceGroupId =
      '${data.connectionId}_${data.mtypeCode}_${data.dtypeCode}';
  return data;
}

void _resolveLocalParsedDataLabels(
  DownloadConfigProvider configProvider,
  ParsedData data,
) {
  data.deviceName = configProvider.getDeviceName(
    data.mtypeCode,
    data.deviceName,
  );
  final labels = resolveLocalCollectionDisplayLabels(
    configProvider,
    deviceCode: data.mtypeCode,
    unitCode: data.dtypeCode,
    currentUnitName: data.unitName,
    currentMaterial: data.material,
  );
  data.unitName = labels.unitName;
  data.material = labels.material;
}

MonitorBoardStats? _localConfigStats(_LocalRelayConfig config) {
  if (config.history.isEmpty) return null;
  final values = config.history.map((item) => item.data.dValue).toList();
  final decimalPlaces = config.history.first.data.nDecimalPlaces;
  return MonitorBoardStats(
    min: values.reduce(math.min),
    max: values.reduce(math.max),
    avg: values.reduce((a, b) => a + b) / values.length,
    count: values.length,
    decimalPlaces: decimalPlaces,
  );
}

String _formatDateTime(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}:${twoDigits(local.second)}';
}

String _recvStatusText(
    CommDataRecvStatus? status, DownloadLanguageProvider lang) {
  return switch (status) {
    CommDataRecvStatus.recving => lang.translate('recv_status.receiving'),
    CommDataRecvStatus.stopped => lang.translate('recv_status.paused'),
    CommDataRecvStatus.waitStart => lang.translate('recv_status.wait_start'),
    _ => lang.translate('mb.local.not_connected'),
  };
}

String _formatDeviceIdMacText(
  DownloadLanguageProvider lang,
  String mac, {
  String? connectionName,
}) {
  if (_looksLikeWindowsSerialPortName(connectionName) ||
      _looksLikeWindowsSerialPortName(mac) ||
      _isWindowsSerialDeviceId(mac)) {
    final portName = (connectionName ?? '').trim();
    if (portName.isNotEmpty) return '串口名: $portName';
    if (_looksLikeWindowsSerialPortName(mac)) return '串口名: $mac';
    return '设备ID: $mac';
  }
  final template = lang.translate('mb.local.device_id_mac');
  if (template == 'mb.local.device_id_mac') {
    return '设备ID/MAC: $mac';
  }
  return template
      .replaceAll('{mac}', mac)
      .replaceAll('{id}', mac)
      .replaceAll('{device_id}', mac);
}

String _formatBluetoothFooter({
  required String? name,
  required String? id,
  required ICommManager? manager,
}) {
  final displayName = (name ?? '').trim();
  final identity = (id ?? '').trim();
  final isSerial = manager?.getDeviceType() == DeviceType.serial ||
      _looksLikeWindowsSerialPortName(displayName) ||
      _isWindowsSerialDeviceId(identity);
  if (isSerial) {
    final parts = <String>[
      if (displayName.isNotEmpty) '串口名: $displayName',
      if (identity.isNotEmpty && identity != displayName) '设备ID: $identity',
    ];
    return parts.join('\n');
  }
  final parts = <String>[
    if (displayName.isNotEmpty) '蓝牙名: $displayName',
    if (identity.isNotEmpty) 'MAC: $identity',
  ];
  return parts.join('\n');
}

bool _sameHardwareId(String? left, String? right) {
  final leftValue = (left ?? '').trim().toLowerCase();
  final rightValue = (right ?? '').trim().toLowerCase();
  if (leftValue.isEmpty || rightValue.isEmpty) return false;
  return leftValue == rightValue;
}

bool _looksLikeWindowsSerialPortName(String? value) {
  final text = (value ?? '').trim();
  return RegExp(r'^(COM\d+|\\\\\.\\COM\d+)(\s*\(.*\))?$', caseSensitive: false)
      .hasMatch(text);
}

bool _isWindowsSerialDeviceId(String? value) {
  return (value ?? '').trim().toLowerCase().startsWith('win-serial-');
}

// 本地草稿已经同步展示到远程采集后，放弃保存也必须显式通知服务端清除
// Redis 实时会话。即使通知失败，本机数据仍照常清理，避免网络问题阻塞用户操作。
Future<void> _discardRemoteMeasurementIfSynced(
  BuildContext context,
  _LocalRelayConfig config,
  String reportId,
) async {
  final user = context.read<UserProvider>();
  final wasSynced = (config.serverDeviceId ?? '').isNotEmpty;
  if (!user.isLoggedIn || (!config.syncToServer && !wasSynced)) return;
  try {
    await MonitorBoardApi(user).uploadLocalRelayData(
      hardwareId: config.connectionMac ?? config.id,
      name: config.name,
      reportId: reportId,
      reportName: config.name,
      packets: const [],
      status: 'discarded',
    );
  } catch (error, stackTrace) {
    Log.w(
      '[MonitorBoardLocal] 通知服务端放弃本地采集失败: '
      'config=${config.id}, reportId=$reportId, error=$error\n$stackTrace',
    );
  }
}

bool _hasActiveMeasurement(_LocalRelayConfig config, ICommManager? manager) {
  return hasActiveLocalCollectionSession(
    activeReportId: config.activeReportId,
    localReceiving: config.localReceiving,
    measurementStatus: config.measurementStatus,
    managerReceiving: manager?.recvStatus == CommDataRecvStatus.recving,
  );
}

void _setManagerReceiveStatus(
  ICommManager manager,
  CommDataRecvStatus next, {
  required String reason,
}) {
  final previous = manager.recvStatus;
  manager.recvStatus = next;
  if (previous == next) return;
  Log.i(
    '[CommState] recvStatus: ${previous.name} -> ${next.name}, '
    'reason=$reason, deviceId=${manager.getDeviceId()}, '
    'connectionId=${manager.connectionId}, usage=${manager.usage.name}',
  );
}

String _commStatusText(CommStatus? status, DownloadLanguageProvider lang) {
  return switch (status) {
    CommStatus.connected => lang.translate('status.connected'),
    CommStatus.disconnectByRemote =>
      lang.translate('status.disconnected_by_remote'),
    CommStatus.disconnectedAfterConnected =>
      lang.translate('status.disconnected'),
    _ => lang.translate('mb.local.not_connected'),
  };
}

/// 获取同步服务器状态的文字描述
String _syncStatusText(
  _LocalRelayConfig config,
  DownloadLanguageProvider lang, [
  bool globalSyncEnabled = true,
]) {
  if (!config.syncToServer) return lang.translate('mb.local.stop_recv_status');
  if (!globalSyncEnabled) return '未启用数据同步';
  if (config.syncing) return lang.translate('mb.local.syncing');
  if (config.lastSyncError != null) {
    return lang.translate('mb.local.sync_failed');
  }
  if (!config.serverActivated) return '待激活';
  if (config.pendingPayloadHex.isNotEmpty) {
    return lang
        .translate('mb.local.pending_sync')
        .replaceAll('{count}', '${config.pendingPayloadHex.length}');
  }
  return lang.translate('mb.local.synced');
}

double _safeDouble(dynamic value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int _safeInt(dynamic value) {
  if (value is int) return value;
  if (value is double) return value.round();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

int? _nullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is double) return value.round();
  return int.tryParse(value.toString());
}

int _pow10(int n) {
  var result = 1;
  for (var i = 0; i < n; i++) {
    result *= 10;
  }
  return result;
}
