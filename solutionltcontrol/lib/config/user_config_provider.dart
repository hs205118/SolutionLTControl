//有些配置绑定对应用户的继承自UserAwareProvider
import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/services/security/token_storage.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/core/utils/log.dart';

import 'user_aware_provider.dart';

class UserConfigProvider extends UserAwareProvider {
  ///是否允许启用巡检
  static const String _useLiteModeKey = 'use_lite_mode';

  ///是否允许启用巡检
  static const String _enableInspectionKey = 'enable_inspection';

  ///是否启用采集巡检大类
  static const String _enableCollectionInspectionGroupKey =
      'enable_collection_inspection_group';

  ///是否启用数据看板大类
  static const String _enableMonitorBoardGroupKey =
      'enable_monitor_board_group';

  ///是否启用数据采集小类
  static const String _enableDataCollectionKey = 'enable_data_collection';

  ///是否启用服务器设备监听小类
  static const String _enableServerMonitorDevicesKey =
      'enable_server_monitor_devices';

  ///是否启用本地设备监听小类
  static const String _enableLocalMonitorDevicesKey =
      'enable_local_monitor_devices';

  ///允许同时连接的设备数量
  static const String _deviceQuantityKey = 'device_quantity';

  ///是否启用同步数据到服务器
  static const String _syncDataKey = 'sync_data';

  ///选择的主题 黑色 和 亮色
  static const String _themeIndexKey = 'theme_index';

  //选择的程序的多语言
  static const String _languageCodeKey = 'language_code';
  //选择程序的配置（设备名字那些）对应的语言
  static const String _configLanguageCodeKey = 'config_language_code';

  ///是否启用模拟设备
  static const String _enableMockDeviceKey = 'enable_mock_device';

  ///是否启用BLE设备过滤（过滤掉无名设备）
  static const String _enableBleFilterKey = 'enable_ble_filter';

  // 修改时间：2026-07-12  修改原因：电脑端采集页的布局与实时值字号改为个人中心统一设置，需持久化并在三个采集入口间共享。
  static const String _desktopGridRowsKey = 'desktop_grid_rows';
  static const String _desktopGridColumnsKey = 'desktop_grid_columns';
  static const String _desktopRealtimeFontSizeKey =
      'desktop_realtime_font_size';
  static const int defaultDesktopRealtimeFontSize = 56;
  static const int minDesktopRealtimeFontSize = 32;
  static const int maxDesktopRealtimeFontSize = 96;

  //使用精简模式
  bool _useLiteMode = false;
  bool _enableInspection = true;
  bool _enableCollectionInspectionGroup = true;
  bool _enableMonitorBoardGroup = true;
  bool _enableDataCollection = true;
  bool _enableServerMonitorDevices = true;
  bool _enableLocalMonitorDevices = true;
  //默认一个
  int _deviceQuantity = 1;

  bool _syncData = false;

  int _themeIndex = 0;

  String _languageCode = '';

  String _configLanguageCode = '';

  bool _enableMockDevice = false;

  bool _enableBleFilter = true; // 默认启用过滤

  // 0 表示自动布局；自定义布局时行、列都为 1～4。
  int _desktopGridRows = 0;
  int _desktopGridColumns = 0;
  int _desktopRealtimeFontSize = defaultDesktopRealtimeFontSize;

  bool _isApplyingRemoteProfileConfig = false;

  Future<void> initialize() async {
    await initializeUser();
    await initializeValue();
  }

  @override
  Future<void> onUserChanged() async {
    await initializeValue();
  }

  Future<void> initializeValue() async {
    //此处只是登录后的值，没登录直接返回的是false
    _enableInspection = await getValue<bool>(_enableInspectionKey) ?? true;
    _enableCollectionInspectionGroup =
        await getValue<bool>(_enableCollectionInspectionGroupKey) ?? true;
    _enableMonitorBoardGroup =
        await getValue<bool>(_enableMonitorBoardGroupKey) ?? true;
    _enableDataCollection =
        await getValue<bool>(_enableDataCollectionKey) ?? true;
    _enableServerMonitorDevices =
        await getValue<bool>(_enableServerMonitorDevicesKey) ?? true;
    _enableLocalMonitorDevices =
        await getValue<bool>(_enableLocalMonitorDevicesKey) ?? true;
    _useLiteMode = await getValue<bool>(_useLiteModeKey) ?? false;
    //没登录直接返回的是1
    _deviceQuantity = await getValue<int>(_deviceQuantityKey) ?? 1;

    _syncData = await getValue<bool>(_syncDataKey) ?? false;

    _themeIndex = await getValue<int>(_themeIndexKey) ?? 0;

    _languageCode = await getValue<String>(_languageCodeKey) ??
        _getDefaultLanguageByRegion();

    debugPrint('初始化语言: $_languageCode');

    _configLanguageCode = await getValue<String>(_configLanguageCodeKey) ??
        _getDefaultLanguageByRegion();

    _enableMockDevice = await getValue<bool>(_enableMockDeviceKey) ?? false;

    _enableBleFilter = await getValue<bool>(_enableBleFilterKey) ?? true;

    // 修改时间：2026-07-12  修改原因：登录与未登录的电脑端都应恢复上次布局偏好，同时对旧版或异常值做边界保护。
    final savedRows = await getValue<int>(_desktopGridRowsKey) ?? 0;
    final savedColumns = await getValue<int>(_desktopGridColumnsKey) ?? 0;
    final savedFontSize = await getValue<int>(_desktopRealtimeFontSizeKey) ??
        defaultDesktopRealtimeFontSize;
    _desktopGridRows = savedRows >= 0 && savedRows <= 4 ? savedRows : 0;
    _desktopGridColumns =
        savedColumns >= 0 && savedColumns <= 4 ? savedColumns : 0;
    if (_desktopGridRows == 0 || _desktopGridColumns == 0) {
      _desktopGridRows = 0;
      _desktopGridColumns = 0;
    }
    _desktopRealtimeFontSize = savedFontSize.clamp(
      minDesktopRealtimeFontSize,
      maxDesktopRealtimeFontSize,
    );

    await _normalizeFeatureEnableSettings();
  }

  Future<void> _normalizeFeatureEnableSettings() async {
    bool changed = false;

    if (_useLiteMode && _enableCollectionInspectionGroup) {
      _enableCollectionInspectionGroup = false;
      changed = true;
      await saveValue<bool>(
        _enableCollectionInspectionGroupKey,
        _enableCollectionInspectionGroup,
      );
    }

    if (_enableCollectionInspectionGroup &&
        !_enableDataCollection &&
        !_enableInspection) {
      _enableDataCollection = true;
      changed = true;
      await saveValue<bool>(_enableDataCollectionKey, _enableDataCollection);
    }

    if (_enableMonitorBoardGroup &&
        !_enableServerMonitorDevices &&
        !_enableLocalMonitorDevices &&
        !_enableInspection &&
        !_useLiteMode) {
      _enableLocalMonitorDevices = true;
      changed = true;
      await saveValue<bool>(
        _enableLocalMonitorDevicesKey,
        _enableLocalMonitorDevices,
      );
    }

    if (!_enableCollectionInspectionGroup &&
        !_enableMonitorBoardGroup &&
        !_useLiteMode &&
        !_enableInspection) {
      _enableMonitorBoardGroup = true;
      _enableLocalMonitorDevices = true;
      changed = true;
      await saveValue<bool>(_enableMonitorBoardGroupKey, true);
      await saveValue<bool>(_enableLocalMonitorDevicesKey, true);
    }

    if (changed) {
      notifyListeners();
    }
  }

  Future<void> setEnableInspection(bool enableInspection) async {
    _enableInspection = enableInspection;
    await saveValue<bool>(_enableInspectionKey, _enableInspection);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setEnableCollectionInspectionGroup(bool enabled) async {
    _enableCollectionInspectionGroup = enabled;
    await saveValue<bool>(_enableCollectionInspectionGroupKey, enabled);
    if (enabled && _useLiteMode) {
      _useLiteMode = false;
      await saveValue<bool>(_useLiteModeKey, _useLiteMode);
    }
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setEnableMonitorBoardGroup(bool enabled) async {
    _enableMonitorBoardGroup = enabled;
    await saveValue<bool>(_enableMonitorBoardGroupKey, enabled);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setEnableDataCollection(bool enabled) async {
    _enableDataCollection = enabled;
    await saveValue<bool>(_enableDataCollectionKey, enabled);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setEnableDataInspection(bool enabled) async {
    await setEnableInspection(enabled);
  }

  Future<void> setEnableServerMonitorDevices(bool enabled) async {
    _enableServerMonitorDevices = enabled;
    await saveValue<bool>(_enableServerMonitorDevicesKey, enabled);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setEnableLocalMonitorDevices(bool enabled) async {
    _enableLocalMonitorDevices = enabled;
    await saveValue<bool>(_enableLocalMonitorDevicesKey, enabled);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setUseLiteMode(bool useLiteMode) async {
    if (_useLiteMode == useLiteMode) {
      return;
    }
    _useLiteMode = useLiteMode;
    await saveValue<bool>(_useLiteModeKey, _useLiteMode);
    if (useLiteMode && _enableCollectionInspectionGroup) {
      _enableCollectionInspectionGroup = false;
      await saveValue<bool>(
        _enableCollectionInspectionGroupKey,
        _enableCollectionInspectionGroup,
      );
    }
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setDeviceQuantity(int quantity) async {
    _deviceQuantity = quantity;
    await saveValue<int>(_deviceQuantityKey, _deviceQuantity);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setSyncData(bool syncData) async {
    _syncData = syncData;
    await saveValue<bool>(_syncDataKey, syncData);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setThemeIndex(int index) async {
    _themeIndex = index;
    await saveValue<int>(_themeIndexKey, _themeIndex);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setLanguageCode(String lang) async {
    _languageCode = lang;
    await saveValue<String>(_languageCodeKey, _languageCode);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setConfigLanguageCode(String configLangaugeCode) async {
    _configLanguageCode = configLangaugeCode;
    await saveValue<String>(_configLanguageCodeKey, _configLanguageCode);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<bool> getEnableInspection() async {
    if (!getCanUseDataInspectionFeatures() || !isLogin()) {
      // Windows 或未登录时不允许巡检
      return false;
    }
    return _enableInspection;
  }

  bool getUseLiteMode() {
    return _useLiteMode;
  }

  Future<bool> getUseLiteModeSync() async {
    return _useLiteMode;
  }

  int getDeviceQuantity() {
    if (!isLogin()) {
      //只要没登录就默认1个
      return 1;
    }
    if (_deviceQuantity < 0) {
      return 9999;
    }
    return _deviceQuantity;
  }

  bool getShowInspectionFeatures() {
    return getShowDataInspectionFeatures();
  }

  bool getEnableCollectionInspectionGroup() {
    return _enableCollectionInspectionGroup;
  }

  bool getEnableMonitorBoardGroup() {
    return _enableMonitorBoardGroup;
  }

  bool getEnableDataCollection() {
    return _enableDataCollection;
  }

  bool getEnableDataInspection() {
    return _enableInspection;
  }

  bool getCanUseDataInspectionFeatures() {
    return defaultTargetPlatform != TargetPlatform.windows;
  }

  bool getEnableServerMonitorDevices() {
    return _enableServerMonitorDevices;
  }

  bool getEnableLocalMonitorDevices() {
    return _enableLocalMonitorDevices;
  }

  bool getShowScanFeatures() {
    return _enableCollectionInspectionGroup || _useLiteMode;
  }

  bool getShowDataCollectionFeatures() {
    return _useLiteMode;
  }

  bool getShowDataInspectionFeatures() {
    return getCanUseDataInspectionFeatures() && isLogin() && _enableInspection;
  }

  // 修改时间：2026-07-12  修改原因：电脑端暂不支持执行巡检采集，但已登录且开启巡检的用户仍需在数据报告中查看已有巡检数据；拆分报告可见性与采集能力判断，避免 Windows 禁用采集时误隐藏报告。
  bool getShowDataInspectionReportFeatures() {
    return isLogin() && _enableInspection;
  }

  bool getShowReportFeatures() {
    return getShowDataCollectionFeatures() ||
        getShowDataInspectionReportFeatures() ||
        getShowMonitorBoardFeatures();
  }

  bool getShowMonitorBoardFeatures() {
    return _enableMonitorBoardGroup &&
        (getShowServerMonitorFeatures() || getShowLocalMonitorFeatures());
  }

  bool getShowServerMonitorFeatures() {
    return _enableMonitorBoardGroup && isLogin() && _enableServerMonitorDevices;
  }

  bool getShowLocalMonitorFeatures() {
    return _enableMonitorBoardGroup && _enableLocalMonitorDevices;
  }

  Future<bool> getSyncData() async {
    return _syncData;
  }

  bool get isSyncDataEnabled => _syncData;

  int getThemeIndex() {
    return _themeIndex;
  }

  String getLanguageCode() {
    return (_languageCode.isEmpty)
        ? _getDefaultLanguageByRegion()
        : _languageCode;
  }

  String getConfigLanguageCode() {
    return (_configLanguageCode.isEmpty)
        ? _getDefaultLanguageByRegion()
        : _configLanguageCode;
  }

  // 根据区域获取默认语言
  String _getDefaultLanguageByRegion() {
    final List<ui.Locale> locales = ui.PlatformDispatcher.instance.locales;
    final ui.Locale systemLocale = locales.isNotEmpty
        ? locales.first
        : ui.PlatformDispatcher.instance.locale;
    final String? countryCode = systemLocale.countryCode;

    // 中国、新加坡、台湾、香港使用中文
    if (countryCode == 'CN' ||
        countryCode == 'SG' ||
        countryCode == 'TW' ||
        countryCode == 'HK') {
      return 'zh_CN';
    }

    // 其他国家使用英文
    return 'en_US';
  }

  /// 设置是否启用模拟设备
  Future<void> setEnableMockDevice(bool enableMockDevice) async {
    _enableMockDevice = enableMockDevice;
    await saveValue<bool>(_enableMockDeviceKey, _enableMockDevice);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  /// 获取是否启用模拟设备
  Future<bool> getEnableMockDevice() async {
    return _enableMockDevice;
  }

  /// 同步获取是否启用模拟设备
  bool getEnableMockDeviceSync() {
    return _enableMockDevice;
  }

  /// 设置是否启用BLE设备过滤
  Future<void> setEnableBleFilter(bool enableBleFilter) async {
    _enableBleFilter = enableBleFilter;
    await saveValue<bool>(_enableBleFilterKey, _enableBleFilter);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  /// 获取是否启用BLE设备过滤
  bool getEnableBleFilter() {
    return _enableBleFilter;
  }

  int getDesktopGridRows() => _desktopGridRows;

  int getDesktopGridColumns() => _desktopGridColumns;

  bool getUseAutomaticDesktopGrid() =>
      _desktopGridRows == 0 || _desktopGridColumns == 0;

  int getDesktopRealtimeFontSize() => _desktopRealtimeFontSize;

  Future<void> setDesktopGridAutomatic() async {
    // 修改时间：2026-07-12  修改原因：自动是新布局的默认状态，行列同时归零可避免出现“自动行+手动列”的混合状态。
    if (getUseAutomaticDesktopGrid()) return;
    _desktopGridRows = 0;
    _desktopGridColumns = 0;
    await saveValue<int>(_desktopGridRowsKey, 0);
    await saveValue<int>(_desktopGridColumnsKey, 0);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setDesktopGridCustom({
    required int rows,
    required int columns,
  }) async {
    final safeRows = rows.clamp(1, 4);
    final safeColumns = columns.clamp(1, 4);
    if (_desktopGridRows == safeRows && _desktopGridColumns == safeColumns) {
      return;
    }
    _desktopGridRows = safeRows;
    _desktopGridColumns = safeColumns;
    await saveValue<int>(_desktopGridRowsKey, safeRows);
    await saveValue<int>(_desktopGridColumnsKey, safeColumns);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Future<void> setDesktopRealtimeFontSize(int size) async {
    final safeSize = size.clamp(
      minDesktopRealtimeFontSize,
      maxDesktopRealtimeFontSize,
    );
    if (_desktopRealtimeFontSize == safeSize) return;
    _desktopRealtimeFontSize = safeSize;
    await saveValue<int>(_desktopRealtimeFontSizeKey, safeSize);
    _scheduleProfileConfigUpload();
    notifyListeners();
  }

  Map<String, dynamic> toProfileConfigJson() {
    return {
      'useLiteMode': _useLiteMode,
      'enableInspection': _enableInspection,
      'enableCollectionInspectionGroup': _enableCollectionInspectionGroup,
      'enableMonitorBoardGroup': _enableMonitorBoardGroup,
      'enableDataCollection': _enableDataCollection,
      'enableServerMonitorDevices': _enableServerMonitorDevices,
      'enableLocalMonitorDevices': _enableLocalMonitorDevices,
      'deviceQuantity': _deviceQuantity,
      'syncData': _syncData,
      'themeIndex': _themeIndex,
      'languageCode': getLanguageCode(),
      'configLanguageCode': getConfigLanguageCode(),
      'enableMockDevice': _enableMockDevice,
      'enableBleFilter': _enableBleFilter,
      'desktopGridRows': _desktopGridRows,
      'desktopGridColumns': _desktopGridColumns,
      'desktopRealtimeFontSize': _desktopRealtimeFontSize,
    };
  }

  Future<void> refreshProfileConfigFromServer() async {
    // 修改时间：2026-07-06  修改原因：用户每次进入个人中心时，如果账号已登录，需要从服务端静默拉取账号最新配置同步到当前设备。
    if (!isLogin()) return;
    try {
      final token = await TokenStorage.read();
      if (token == null || token.isEmpty) return;
      final response = await http.get(
        Uri.parse('${AppConfig.instance.urlServer}/api/userProfileConfig'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return;
      final text = utf8.decode(response.bodyBytes, allowMalformed: true);
      if (!text.trimLeft().startsWith('{')) return;
      final body = (jsonDecode(text) as Map).cast<String, dynamic>();
      if (body['Success'] == true) {
        await applyRemoteProfileConfig(body['ProfileConfig']);
      }
    } catch (e) {
      Log.w('[UserConfigProvider] refresh profile config skipped: $e');
    }
  }

  Future<void> applyRemoteProfileConfig(Object? rawConfig) async {
    // 修改时间：2026-07-06  修改原因：登录、token 校验和进入个人中心都会收到远端配置；应用前逐字段校验，坏字段直接跳过，避免客户端崩溃或写入异常值。
    final config = _sanitizeRemoteProfileConfig(rawConfig);
    if (config.isEmpty) return;

    _isApplyingRemoteProfileConfig = true;
    try {
      if (config.containsKey('useLiteMode')) {
        _useLiteMode = config['useLiteMode'] as bool;
        await saveValue<bool>(_useLiteModeKey, _useLiteMode);
      }
      if (config.containsKey('enableInspection')) {
        _enableInspection = config['enableInspection'] as bool;
        await saveValue<bool>(_enableInspectionKey, _enableInspection);
      }
      if (config.containsKey('enableCollectionInspectionGroup')) {
        _enableCollectionInspectionGroup =
            config['enableCollectionInspectionGroup'] as bool;
        await saveValue<bool>(
          _enableCollectionInspectionGroupKey,
          _enableCollectionInspectionGroup,
        );
      }
      if (config.containsKey('enableMonitorBoardGroup')) {
        _enableMonitorBoardGroup = config['enableMonitorBoardGroup'] as bool;
        await saveValue<bool>(
          _enableMonitorBoardGroupKey,
          _enableMonitorBoardGroup,
        );
      }
      if (config.containsKey('enableDataCollection')) {
        _enableDataCollection = config['enableDataCollection'] as bool;
        await saveValue<bool>(_enableDataCollectionKey, _enableDataCollection);
      }
      if (config.containsKey('enableServerMonitorDevices')) {
        _enableServerMonitorDevices =
            config['enableServerMonitorDevices'] as bool;
        await saveValue<bool>(
          _enableServerMonitorDevicesKey,
          _enableServerMonitorDevices,
        );
      }
      if (config.containsKey('enableLocalMonitorDevices')) {
        _enableLocalMonitorDevices =
            config['enableLocalMonitorDevices'] as bool;
        await saveValue<bool>(
          _enableLocalMonitorDevicesKey,
          _enableLocalMonitorDevices,
        );
      }
      if (config.containsKey('deviceQuantity')) {
        _deviceQuantity = config['deviceQuantity'] as int;
        await saveValue<int>(_deviceQuantityKey, _deviceQuantity);
      }
      if (config.containsKey('syncData')) {
        _syncData = config['syncData'] as bool;
        await saveValue<bool>(_syncDataKey, _syncData);
      }
      if (config.containsKey('themeIndex')) {
        _themeIndex = config['themeIndex'] as int;
        await saveValue<int>(_themeIndexKey, _themeIndex);
      }
      if (config.containsKey('languageCode')) {
        _languageCode = config['languageCode'] as String;
        await saveValue<String>(_languageCodeKey, _languageCode);
      }
      if (config.containsKey('configLanguageCode')) {
        _configLanguageCode = config['configLanguageCode'] as String;
        await saveValue<String>(_configLanguageCodeKey, _configLanguageCode);
      }
      if (config.containsKey('enableMockDevice')) {
        _enableMockDevice = config['enableMockDevice'] as bool;
        await saveValue<bool>(_enableMockDeviceKey, _enableMockDevice);
      }
      if (config.containsKey('enableBleFilter')) {
        _enableBleFilter = config['enableBleFilter'] as bool;
        await saveValue<bool>(_enableBleFilterKey, _enableBleFilter);
      }
      if (config.containsKey('desktopGridRows') &&
          config.containsKey('desktopGridColumns')) {
        _desktopGridRows = config['desktopGridRows'] as int;
        _desktopGridColumns = config['desktopGridColumns'] as int;
        await saveValue<int>(_desktopGridRowsKey, _desktopGridRows);
        await saveValue<int>(_desktopGridColumnsKey, _desktopGridColumns);
      }
      if (config.containsKey('desktopRealtimeFontSize')) {
        _desktopRealtimeFontSize = config['desktopRealtimeFontSize'] as int;
        await saveValue<int>(
          _desktopRealtimeFontSizeKey,
          _desktopRealtimeFontSize,
        );
      }
      await _normalizeFeatureEnableSettings();
      notifyListeners();
    } catch (e) {
      Log.w('[UserConfigProvider] apply profile config skipped: $e');
    } finally {
      _isApplyingRemoteProfileConfig = false;
    }
  }

  Map<String, dynamic> _sanitizeRemoteProfileConfig(Object? rawConfig) {
    if (rawConfig is! Map) return {};
    final raw = rawConfig.cast<String, dynamic>();
    final config = <String, dynamic>{};

    void putBool(String key) {
      final value = raw[key];
      if (value is bool) config[key] = value;
    }

    putBool('useLiteMode');
    putBool('enableInspection');
    putBool('enableCollectionInspectionGroup');
    putBool('enableMonitorBoardGroup');
    putBool('enableDataCollection');
    putBool('enableServerMonitorDevices');
    putBool('enableLocalMonitorDevices');
    putBool('syncData');
    putBool('enableMockDevice');
    putBool('enableBleFilter');

    // 修改时间：2026-07-12  修改原因：账号端下发的布局只允许完整的自动组合或 1～4 行列组合，防止异常配置导致网格除零或越界。
    final desktopRows = raw['desktopGridRows'];
    final desktopColumns = raw['desktopGridColumns'];
    if (desktopRows is int && desktopColumns is int) {
      final automatic = desktopRows == 0 && desktopColumns == 0;
      final custom = desktopRows >= 1 &&
          desktopRows <= 4 &&
          desktopColumns >= 1 &&
          desktopColumns <= 4;
      if (automatic || custom) {
        config['desktopGridRows'] = desktopRows;
        config['desktopGridColumns'] = desktopColumns;
      }
    }
    final desktopFontSize = raw['desktopRealtimeFontSize'];
    if (desktopFontSize is int &&
        desktopFontSize >= minDesktopRealtimeFontSize &&
        desktopFontSize <= maxDesktopRealtimeFontSize) {
      config['desktopRealtimeFontSize'] = desktopFontSize;
    }

    final deviceQuantity = raw['deviceQuantity'];
    if (deviceQuantity is int &&
        (deviceQuantity == -1 ||
            (deviceQuantity >= 1 && deviceQuantity <= 10))) {
      config['deviceQuantity'] = deviceQuantity;
    }

    final themeIndex = raw['themeIndex'];
    if (themeIndex is int && themeIndex >= 0 && themeIndex <= 20) {
      config['themeIndex'] = themeIndex;
    }

    void putLanguage(String key) {
      final value = raw[key];
      if (value is String &&
          RegExp(r'^[A-Za-z0-9_-]{2,20}$').hasMatch(value.trim())) {
        config[key] = value.trim();
      }
    }

    putLanguage('languageCode');
    putLanguage('configLanguageCode');
    return config;
  }

  void _scheduleProfileConfigUpload() {
    // 修改时间：2026-07-06  修改原因：任一设备修改个人中心配置后需要静默保存到账号，其他设备下次进入或登录时可同步最新值。
    if (_isApplyingRemoteProfileConfig || !isLogin()) return;
    unawaited(_uploadProfileConfigSilently());
  }

  Future<void> _uploadProfileConfigSilently() async {
    try {
      final token = await TokenStorage.read();
      if (token == null || token.isEmpty) return;
      await http
          .put(
            Uri.parse('${AppConfig.instance.urlServer}/api/userProfileConfig'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'Config': toProfileConfigJson()}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      Log.w('[UserConfigProvider] upload profile config skipped: $e');
    }
  }
}
