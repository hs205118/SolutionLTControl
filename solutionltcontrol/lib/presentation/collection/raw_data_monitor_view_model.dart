import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/core/utils/format_utils.dart';
import 'package:solutionltcontrol/data/datasources/communication/connection.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';
import 'package:solutionltcontrol/services/communication/generic_comm_manager.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class LiteCollectionDeviceConfig {
  final String deviceId;
  String name;
  bool nameConfigured;

  LiteCollectionDeviceConfig({
    required this.deviceId,
    required this.name,
    this.nameConfigured = true,
  });

  factory LiteCollectionDeviceConfig.fromJson(Map<String, dynamic> json) {
    return LiteCollectionDeviceConfig(
      deviceId: json['deviceId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      nameConfigured: json['nameConfigured'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'name': name,
        'nameConfigured': nameConfigured,
      };
}

class LiteCollectionDeviceEntry {
  final LiteCollectionDeviceConfig config;
  final ICommManager? manager;

  const LiteCollectionDeviceEntry({
    required this.config,
    required this.manager,
  });

  String get deviceId => config.deviceId;
  String get name => config.name;
}

class RawDataMonitorViewModel extends ChangeNotifier {
  final SimpleDataProcessor _dataProcessor;
  static const _configsStorageKey = 'lite_collection_device_configs';
  static const _uuid = Uuid();
  // 修改：现在只需要一个订阅
  StreamSubscription? _subscription;
  final Map<ICommManager, StreamSubscription> _managerStateSubs = {};
  final Set<ICommManager> _idleDisconnectCleanups = {};
  bool _disposed = false;

  final List<LiteCollectionDeviceConfig> _configs = [];

  /// 存储每个设备的原始数据
  final Map<String, StringBuffer> _rawDataBuffers = {};

  /// 记录每个设备最后一次解析出的设备名，断开后 manager 不在时用于显示兜底。
  final Map<String, String> _lastParsedDeviceNames = {};

  /// 管理卡片的折叠状态
  final Set<String> _collapsedCardIds = {};

  RawDataMonitorViewModel(this._dataProcessor) {
    unawaited(_loadConfigs());
    // 修改：调用新的监听方法
    _listenToRawDataStream();
    _dataProcessor.multiCommManager.addListener(_handleManagerChanged);
    _attachManagerStateListeners();
  }

  void _handleManagerChanged() {
    _attachManagerStateListeners();
    _ensureConfigsForCurrentManagers();
    _rememberParsedDeviceNamesForManagers();
    if (!_disposed) notifyListeners();
  }

  void _attachManagerStateListeners() {
    final currentManagers = _dataProcessor.multiCommManager.managers.toSet();
    final removedManagers = _managerStateSubs.keys
        .where((manager) => !currentManagers.contains(manager))
        .toList();
    for (final manager in removedManagers) {
      _managerStateSubs.remove(manager)?.cancel();
    }
    for (final manager in currentManagers.where(
      (manager) =>
          manager.usage == CommManagerUsage.liteCollection &&
          manager is GenericCommManager,
    )) {
      if (_managerStateSubs.containsKey(manager)) continue;
      final genericManager = manager as GenericCommManager;
      _managerStateSubs[manager] =
          genericManager.connectionEvents.listen((event) {
        if (!event.connected) {
          unawaited(_removeDisconnectedManagerWithoutMeasurement(manager));
        }
        if (!_disposed) notifyListeners();
      });
    }
  }

  Future<void> _removeDisconnectedManagerWithoutMeasurement(
    ICommManager manager,
  ) async {
    // 断连后仅在测量仍未结束时保留 manager，供用户重新连接或结束检测。
    // 报告已经保存/放弃（或从未开始测量）时，连接对象不再代表活动会话，
    // 应移除并让卡片恢复为最初的未连接状态。
    if (manager.activeRawDataCollectionRecordId?.isNotEmpty == true ||
        !_dataProcessor.multiCommManager.managers.contains(manager) ||
        !_idleDisconnectCleanups.add(manager)) {
      return;
    }
    try {
      manager.recvStatus = CommDataRecvStatus.waitStart;
      await _dataProcessor.multiCommManager.removeManager(manager);
    } finally {
      _idleDisconnectCleanups.remove(manager);
    }
  }

  /// 公开设备配置列表，并附着当前同 MAC 的连接。
  List<LiteCollectionDeviceEntry> get deviceList {
    _ensureConfigsForCurrentManagers(persist: false);
    return _configs
        .map(
          (config) => LiteCollectionDeviceEntry(
            config: config,
            manager: _managerForDeviceId(config.deviceId),
          ),
        )
        .toList();
  }

  /// 获取特定设备的原始数据
  String getRawData(String deviceId) =>
      _rawDataBuffers[deviceId]?.toString() ?? '';

  String getParsedDeviceName(LiteCollectionDeviceEntry entry) {
    final liveName = _rememberParsedDeviceNameForManager(entry.manager);
    if (liveName.isNotEmpty) return liveName;

    final cachedName = _lastParsedDeviceNames[entry.deviceId]?.trim() ?? '';
    if (cachedName.isNotEmpty) return cachedName;

    return _rememberParsedDeviceNameFromHistory(entry.deviceId);
  }

  /// 修改：监听来自 SimpleDataProcessor 的集中式原始数据流
  void _listenToRawDataStream() {
    // 初始化所有已知设备的缓冲区
    for (var entry in deviceList) {
      _rawDataBuffers.putIfAbsent(entry.deviceId, () => StringBuffer());
    }

    _subscription =
        _dataProcessor.rawConnectionDataStream.listen((ConnectionData data) {
      final manager = _dataProcessor.multiCommManager.getManagerByConnectionId(
        data.connectionId,
      );
      if (manager?.usage != CommManagerUsage.liteCollection) return;

      final hexString = FormatUtils.bytesToAsciiString(data.bytes);
      final deviceId = manager!.getDeviceId();
      _ensureConfigForManager(manager);
      _rememberParsedDeviceNameForManager(manager);

      // 确保缓冲区存在
      final buffer =
          _rawDataBuffers.putIfAbsent(deviceId, () => StringBuffer());

      buffer.writeln(hexString);
      if (!_disposed) notifyListeners();
    });
  }

  /// 切换单个卡片的折叠状态
  void toggleCard(String deviceId) {
    if (_collapsedCardIds.contains(deviceId)) {
      _collapsedCardIds.remove(deviceId);
    } else {
      _collapsedCardIds.add(deviceId);
    }
    if (!_disposed) notifyListeners();
  }

  /// 切换所有卡片的折叠状态
  void toggleAllCards() {
    if (allCardsCollapsed) {
      _collapsedCardIds.clear(); // 全部展开
    } else {
      // 全部折叠
      _collapsedCardIds.addAll(deviceList.map((d) => d.deviceId));
    }
    if (!_disposed) notifyListeners();
  }

  /// 检查卡片是否折叠
  bool isCardCollapsed(String deviceId) => _collapsedCardIds.contains(deviceId);

  /// 是否所有卡片都已折叠
  bool get allCardsCollapsed => _collapsedCardIds.length == deviceList.length;

  Future<void> renameDevice(
      LiteCollectionDeviceEntry entry, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final device = entry.manager;
    entry.config.name = trimmed;
    entry.config.nameConfigured = true;
    if (device is GenericCommManager) {
      device.showName = trimmed;
    }
    await _saveConfigs();
    await GetIt.I<AppDatabase>().update(
      'RawDataCollectionRecord',
      {
        'showName': trimmed,
        'updateDateTime': DateTime.now().toIso8601String(),
        'syncStatus': 0,
        'version': 1,
      },
      where: 'uid LIKE ? AND dataStatus = ?',
      whereArgs: ['${_recordPrefix(entry.deviceId)}%', 0],
    );
    if (!_disposed) notifyListeners();
  }

  Future<void> deleteDeviceConfig(LiteCollectionDeviceEntry entry) async {
    final device = entry.manager;
    if (device?.status == CommStatus.connected) return;

    final records = await _loadDeviceRecords(entry.deviceId);
    for (final record in records) {
      await _dataProcessor.deleteRawCollectionData(record.uid);
    }
    _rawDataBuffers.remove(entry.deviceId);
    _lastParsedDeviceNames.remove(entry.deviceId);
    _collapsedCardIds.remove(entry.deviceId);
    _configs.removeWhere((config) => config.deviceId == entry.deviceId);
    await _saveConfigs();
    if (device != null) {
      device.activeRawDataCollectionRecordId = null;
      await _dataProcessor.multiCommManager.removeManager(device);
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> deleteRecord(String recordId) async {
    await _dataProcessor.deleteRawCollectionData(recordId);
    if (!_disposed) notifyListeners();
  }

  Future<void> disconnectDevice(LiteCollectionDeviceEntry entry) async {
    final device = entry.manager;
    if (device == null) return;
    if (device.recvStatus == CommDataRecvStatus.recving ||
        device.activeRawDataCollectionRecordId?.isNotEmpty == true) {
      return;
    }
    await _dataProcessor.multiCommManager.disconnectManager(device);
    if (!_disposed) notifyListeners();
  }

  Future<void> startOrResumeReceiving(LiteCollectionDeviceEntry entry) async {
    final device = entry.manager;
    if (device == null) return;
    if (device.status == CommStatus.disconnectByRemote) {
      final restarted =
          await _dataProcessor.multiCommManager.restartManager(device);
      if (!restarted) return;
    }
    if (device.status == CommStatus.disconnectedAfterConnected) {
      return;
    }
    if (device.recvStatus == CommDataRecvStatus.stopped &&
        device.activeRawDataCollectionRecordId?.isNotEmpty == true) {
      await device.resumeReceivingData();
    } else {
      device.activeRawDataCollectionRecordId = _newRecordId(entry.deviceId);
      device.dataCollectionHaveSaved = false;
      _rawDataBuffers[entry.deviceId] = StringBuffer();
      await device.startReceivingData();
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> pauseReceiving(LiteCollectionDeviceEntry entry) async {
    final device = entry.manager;
    if (device == null) return;
    await device.pauseReceivingData();
    if (!_disposed) notifyListeners();
  }

  Future<void> finishReceiving(
    LiteCollectionDeviceEntry entry,
    String reportName,
  ) async {
    final device = entry.manager;
    if (device == null) return;
    final disconnectedByRemote = device.status == CommStatus.disconnectByRemote;
    final recordId = device.activeRawDataCollectionRecordId;
    // 蓝牙已经被设备端主动断开时，连接本身已不存在。结束检测只需
    // 完成本地报告流程，不能再要求用户断开，也不能再操作该蓝牙连接。
    if (device.status == CommStatus.connected) {
      await device.pauseReceivingData();
    }
    if (recordId != null && recordId.isNotEmpty) {
      await GetIt.I<AppDatabase>().update(
        'RawDataCollectionRecord',
        {
          'showName': reportName.trim(),
          'updateDateTime': DateTime.now().toIso8601String(),
          'syncStatus': 0,
          'version': 1,
        },
        where: 'uid = ?',
        whereArgs: [recordId],
      );
      await _dataProcessor.submitRawDataCollectionData(recordId);
      device.dataCollectionHaveSaved = true;
    }
    device.activeRawDataCollectionRecordId = null;
    device.recvStatus = CommDataRecvStatus.waitStart;
    await _removeRemotelyDisconnectedManager(device, disconnectedByRemote);
    if (!_disposed) notifyListeners();
  }

  Future<void> discardReceiving(LiteCollectionDeviceEntry entry) async {
    final device = entry.manager;
    if (device == null) return;
    final disconnectedByRemote = device.status == CommStatus.disconnectByRemote;
    final recordId = device.activeRawDataCollectionRecordId;
    if (device.status == CommStatus.connected) {
      await device.pauseReceivingData();
    }
    if (recordId != null && recordId.isNotEmpty) {
      await _dataProcessor.deleteRawCollectionData(recordId);
    }
    device.activeRawDataCollectionRecordId = null;
    device.dataCollectionHaveSaved = false;
    device.recvStatus = CommDataRecvStatus.waitStart;
    _rawDataBuffers[entry.deviceId] = StringBuffer();
    await _removeRemotelyDisconnectedManager(device, disconnectedByRemote);
    if (!_disposed) notifyListeners();
  }

  Future<void> _removeRemotelyDisconnectedManager(
    ICommManager device,
    bool disconnectedByRemote,
  ) async {
    if (!disconnectedByRemote) return;

    // 本次检测已经真正结束，不再保留 disconnectByRemote 状态对象。
    // 配置仍然保留，移除 manager 后卡片显示为最初的“连接设备”状态。
    await _dataProcessor.multiCommManager.removeManager(device);
  }

  Future<RawDataCollectionRecordEntity?> loadDeviceRecord(
    LiteCollectionDeviceEntry entry,
  ) async {
    final records = await _loadDeviceRecords(entry.deviceId);
    if (records.isEmpty) return null;
    final record = records.first;
    record.packets = await GetIt.I<AppDatabase>()
        .getRawDataCollectionPacketsById(record.uid);
    return record;
  }

  Future<List<RawDataCollectionRecordEntity>> loadDeviceRecords(
    LiteCollectionDeviceEntry entry,
  ) {
    return _loadDeviceRecords(entry.deviceId);
  }

  String recordPrefixForDevice(String deviceId) => _recordPrefix(deviceId);

  Future<RawDataCollectionRecordEntity> loadRecordPackets(
    RawDataCollectionRecordEntity record,
  ) async {
    record.packets = await GetIt.I<AppDatabase>()
        .getRawDataCollectionPacketsById(record.uid);
    return record;
  }

  Future<List<RawDataCollectionRecordEntity>> _loadDeviceRecords(
    String deviceId,
  ) async {
    final records = await GetIt.I<AppDatabase>().getRawDataCollectionRecords(
      where: 'uid LIKE ?',
      whereArgs: ['${_recordPrefix(deviceId)}%'],
    );
    records.sort((a, b) {
      final aTime = a.createDateTime ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime = b.createDateTime ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });
    return records;
  }

  String _recordPrefix(String deviceId) => 'lite_${_safeIdentity(deviceId)}_';

  String _newRecordId(String deviceId) {
    return '${_recordPrefix(deviceId)}${_uuid.v4()}';
  }

  ICommManager? _managerForDeviceId(String deviceId) {
    final managers = _dataProcessor.multiCommManager.managers
        .where((manager) =>
            manager.usage == CommManagerUsage.liteCollection &&
            _sameDeviceId(manager.getDeviceId(), deviceId))
        .toList();
    if (managers.isEmpty) return null;
    final active = managers.cast<ICommManager?>().firstWhere(
          (manager) => manager?.status != CommStatus.disconnectedAfterConnected,
          orElse: () => null,
        );
    return active ?? managers.last;
  }

  void _ensureConfigsForCurrentManagers({bool persist = true}) {
    var changed = false;
    for (final manager in _dataProcessor.multiCommManager.managers.where(
      (manager) => manager.usage == CommManagerUsage.liteCollection,
    )) {
      changed = _ensureConfigForManager(manager, persist: false) || changed;
    }
    if (changed && persist) {
      unawaited(_saveConfigs());
    }
  }

  bool _ensureConfigForManager(
    ICommManager manager, {
    bool persist = true,
  }) {
    final deviceId = manager.getDeviceId();
    final existing = _configs.cast<LiteCollectionDeviceConfig?>().firstWhere(
          (config) => _sameDeviceId(config?.deviceId, deviceId),
          orElse: () => null,
        );
    if (existing != null) {
      final existingName = existing.name.trim();
      if (existingName.isNotEmpty) {
        if (manager is GenericCommManager) {
          manager.showName = existing.name;
        }
        return false;
      }

      existing.name = manager.getShowName();
      existing.nameConfigured = false;
      if (persist) unawaited(_saveConfigs());
      return true;
    }
    _configs.add(
      LiteCollectionDeviceConfig(
        deviceId: deviceId,
        name: manager.getShowName(),
        nameConfigured: false,
      ),
    );
    if (persist) unawaited(_saveConfigs());
    return true;
  }

  void _rememberParsedDeviceNamesForManagers() {
    for (final manager in _dataProcessor.multiCommManager.managers.where(
      (manager) => manager.usage == CommManagerUsage.liteCollection,
    )) {
      _rememberParsedDeviceNameForManager(manager);
    }
  }

  String _rememberParsedDeviceNameForManager(ICommManager? manager) {
    if (manager == null) return '';
    final parsedName = manager.getLastPacket()?.deviceName.trim() ?? '';
    if (parsedName.isNotEmpty) {
      _lastParsedDeviceNames[manager.getDeviceId()] = parsedName;
    }
    return parsedName;
  }

  String _rememberParsedDeviceNameFromHistory(String deviceId) {
    for (final group in _dataProcessor.listDeviceGroupData) {
      for (final data in group.data.reversed) {
        if (data.deviceId != deviceId) continue;
        final parsedName = data.deviceName.trim();
        if (parsedName.isEmpty) continue;
        _lastParsedDeviceNames[deviceId] = parsedName;
        return parsedName;
      }
    }
    return '';
  }

  Future<void> _loadConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_configsStorageKey);
    if (raw != null && raw.isNotEmpty) {
      final list = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((item) => LiteCollectionDeviceConfig.fromJson(
                item.cast<String, dynamic>(),
              ))
          .where((config) => config.deviceId.isNotEmpty)
          .toList();
      _configs
        ..clear()
        ..addAll(_dedupeConfigsByDeviceId(list));
    }
    _ensureConfigsForCurrentManagers();
    if (!_disposed) notifyListeners();
  }

  Future<void> _saveConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _configsStorageKey,
      jsonEncode(_configs.map((config) => config.toJson()).toList()),
    );
  }

  String _safeIdentity(String value) {
    return value.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
  }

  List<LiteCollectionDeviceConfig> _dedupeConfigsByDeviceId(
    List<LiteCollectionDeviceConfig> configs,
  ) {
    final result = <LiteCollectionDeviceConfig>[];
    for (final config in configs) {
      final existingIndex = result.indexWhere(
        (item) => _sameDeviceId(item.deviceId, config.deviceId),
      );
      if (existingIndex < 0) {
        result.add(config);
        continue;
      }
      final existing = result[existingIndex];
      if (!existing.nameConfigured && config.nameConfigured) {
        result[existingIndex] = config;
      }
    }
    return result;
  }

  bool _sameDeviceId(String? left, String? right) {
    final leftValue = (left ?? '').trim().toLowerCase();
    final rightValue = (right ?? '').trim().toLowerCase();
    if (leftValue.isEmpty || rightValue.isEmpty) return false;
    return leftValue == rightValue;
  }

  @override
  void dispose() {
    // 修改：取消单个订阅
    _disposed = true;
    _subscription?.cancel();
    for (final subscription in _managerStateSubs.values) {
      subscription.cancel();
    }
    _managerStateSubs.clear();
    _idleDisconnectCleanups.clear();
    _dataProcessor.multiCommManager.removeListener(_handleManagerChanged);
    super.dispose();
  }
}
