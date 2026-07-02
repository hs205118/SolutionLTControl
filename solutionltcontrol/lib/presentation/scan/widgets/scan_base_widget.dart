// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/core/utils/exten_utils.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/device_data_handler.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/lite_mode_data_handler.dart';
import 'package:solutionltcontrol/presentation/scan/widgets/normal_mode_data_handler.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';
import '../../../../data/datasources/communication/connection.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:provider/provider.dart';

// 基类抽象 Widget
abstract class ScanBaseWidget extends StatefulWidget {
  final MultiCommManager multi;
  final bool showConnectedDevices;
  final CommManagerUsage managerUsage;

  const ScanBaseWidget({
    super.key,
    required this.multi,
    this.showConnectedDevices = true,
    this.managerUsage = CommManagerUsage.normalCollection,
  });
}

// 基类 State
abstract class ScanBaseWidgetState<T extends ScanBaseWidget> extends State<T> {
  @protected
  late List<ICommManager> connectedDevices;

  /// 新增：根据当前模式创建对应的数据处理器
  DeviceDataHandler _createDataHandler(
    ICommManager device,
    SimpleDataProcessor processor,
  ) {
    if (device.usage == CommManagerUsage.liteCollection) {
      return LiteModeDataHandler(device, processor);
    } else {
      return NormalModeDataHandler(device, processor);
    }
  }

  String? _errorMessage;

  // 订阅管理
  final Map<ICommManager, StreamSubscription<ConnectionEvent>> _mgrSubs = {};

  // 全局操作锁 - 确保同一时间只有一个操作在执行
  Object? _currentOperationToken;
  String? _currentOperationLabel;
  Timer? _operationTimeoutTimer;

  // 防止重复弹相同的断开提示
  bool _isShowingRemoteDisconnectDialog = false;

  @override
  void initState() {
    super.initState();
    try {
      refreshConnectedDevices();
    } catch (e) {
      setState(() {
        final lang = context.read<DownloadLanguageProvider>();
        _errorMessage = '${lang.translate('init_failed')}$e';
      });
    }
  }

  @override
  void dispose() {
    for (final sub in _mgrSubs.values) {
      sub.cancel();
    }
    _mgrSubs.clear();
    _operationTimeoutTimer?.cancel();
    super.dispose();
  }

  // 子类需要实现的抽象方法
  DeviceType get deviceType;
  Widget buildScanningWidget(BuildContext context);

  // 子类可选实现：保存数据的回调
  Future<bool> onSaveDataRequest(
      ICommManager device,
      SimpleDataProcessor processor,
      UserConfigProvider userConfigProvider) async {
    final handler = _createDataHandler(device, processor);
    return await handler.saveData();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    // 如果有错误，显示错误页面
    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(lang.translate('common.error')),
          backgroundColor: Colors.red,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  lang.translate('scan.page_load_failed'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _errorMessage = null;
                    });
                    try {
                      refreshConnectedDevices();
                    } catch (e) {
                      setState(() {
                        _errorMessage =
                            '${lang.translate('common.retry_failed_prefix')}$e';
                      });
                    }
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(lang.translate('common.retry')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final scanning = Builder(
      builder: (context) {
        try {
          return buildScanningWidget(context);
        } catch (e, stackTrace) {
          debugPrint(
            '[$runtimeType] Error in buildScanningWidget: $e',
          );
          debugPrint('[$runtimeType] StackTrace: $stackTrace');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.warning,
                    size: 48,
                    color: Colors.orange,
                  ),
                  const SizedBox(height: 8),
                  Text(lang.translate('scan.ui_load_failed')),
                  Text(
                    '$e',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }
      },
    );

    if (!widget.showConnectedDevices) {
      return Scaffold(body: SafeArea(child: scanning));
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // 已连接设备列表 - 在顶部
            Expanded(flex: 1, child: _buildConnectedDevicesList()),

            const Divider(height: 1, thickness: 2),

            // 扫描/连接界面 - 在底部
            Expanded(
              flex: 1,
              child: scanning,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectedDevicesList() {
    final operationBanner = _buildOperationBanner();
    final lang = context.watch<DownloadLanguageProvider>();

    final visibleDevices = connectedDevices
        .where((d) => d.status != CommStatus.disconnectedAfterConnected)
        .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                lang.translate('scan.connected_devices'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: hasActiveOperation
                    ? null
                    : () {
                        try {
                          refreshConnectedDevices();
                          showMessage(lang.translate('scan.list_refreshed'));
                        } catch (e) {
                          showMessage(
                            '${lang.translate('scan.refresh_failed_prefix')}$e',
                          );
                        }
                      },
                tooltip: lang.translate('scan.refresh_list'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 操作中提示横幅
          if (operationBanner != null) ...[
            operationBanner,
            const SizedBox(height: 12),
          ],

          Expanded(
            child: visibleDevices.isEmpty
                ? Center(
                    child: Text(
                      lang.translate('scan.no_connected_devices'),
                      style: const TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  )
                : ListView.builder(
                    itemCount: visibleDevices.length,
                    itemBuilder: (context, index) {
                      final device = visibleDevices[index];
                      final isThisDeviceOperating = isOperationOwnedBy(device);

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    _getDeviceIcon(),
                                    color: _getStatusColor(device.status),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // 连接状态 + 设备名称
                                        Tooltip(
                                          message:
                                              '${_getDeviceDisplayName(device)} • ${lang.translate('scan.status')}: ${_getStatusText(device.status)}',
                                          child: Text.rich(
                                            TextSpan(
                                              children: [
                                                TextSpan(
                                                  text: _getStatusText(
                                                      device.status),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                          color:
                                                              _getStatusColor(
                                                                  device
                                                                      .status)),
                                                ),
                                                const TextSpan(text: '  •  '),
                                                TextSpan(
                                                  text: _getDeviceDisplayName(
                                                      device),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                              ],
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            softWrap: false,
                                          ),
                                        ),
                                        // 数据接收状态（仅在已连接时显示）
                                        if (device.status ==
                                            CommStatus.connected)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 4),
                                            child: Text(
                                              '${lang.translate('scan.data_recv_status')}: ${_getRecvStatusText(device.recvStatus)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: _getRecvStatusColor(
                                                    device.recvStatus),
                                              ),
                                            ),
                                          ),
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Text(
                                            '${lang.translate('scan.connection_source')}: ${_getUsageDisplayName(device.usage, lang)}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: device.usage ==
                                                      widget.managerUsage
                                                  ? Colors.blueGrey
                                                  : Colors.deepPurple,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              // 按钮放在下方，靠右
                              Align(
                                alignment: Alignment.centerRight,
                                child: _buildDeviceActions(
                                    device, isThisDeviceOperating),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  int getConnectedDevicesQty() {
    return connectedDevices
        .where((d) =>
            d.status == CommStatus.connected ||
            d.status == CommStatus.disconnectByRemote)
        .length;
  }

  Widget? _buildOperationBanner() {
    if (_currentOperationLabel == null) return null;
    final lang = context.read<DownloadLanguageProvider>();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.orange,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$_currentOperationLabel${lang.translate('common.please_wait_ellipsis')}',
              style: const TextStyle(color: Colors.orange),
            ),
          ),
        ],
      ),
    );
  }

  /// 申请全局操作锁
  @protected
  bool acquireOperationLock(
    String label, {
    required Object token,
    Duration timeout = const Duration(seconds: 30),
  }) {
    if (!mounted) return false;
    final lang = context.read<DownloadLanguageProvider>();
    if (_currentOperationToken != null && _currentOperationToken != token) {
      showMessage(
        '${lang.translate('common.executing')} "$_currentOperationLabel"${lang.translate('common.please_try_later')}',
      );
      return false;
    }

    _currentOperationToken = token;
    _currentOperationLabel = label;
    _operationTimeoutTimer?.cancel();
    _operationTimeoutTimer = Timer(timeout, () {
      if (mounted && _currentOperationToken == token) {
        showMessage(
          '${lang.translate('common.operation')} "$_currentOperationLabel" ${lang.translate('common.timeout_auto_canceled')}',
        );
        releaseOperationLock(token);
      }
    });

    if (mounted) {
      setState(() {});
    }
    return true;
  }

  /// 释放全局操作锁
  @protected
  void releaseOperationLock(Object token) {
    if (_currentOperationToken != token) return;

    _operationTimeoutTimer?.cancel();
    _operationTimeoutTimer = null;
    _currentOperationToken = null;
    _currentOperationLabel = null;

    if (mounted) {
      setState(() {});
    }
  }

  /// 当前是否存在全局互斥操作
  @protected
  bool get hasActiveOperation => _currentOperationToken != null;

  /// 判断给定 token 是否为当前互斥锁的持有者
  @protected
  bool isOperationOwnedBy(Object token) => _currentOperationToken == token;

  Widget _buildDeviceActions(ICommManager device, bool isThisDeviceOperating) {
    final hasOtherOperation = hasActiveOperation && !isThisDeviceOperating;

    if (device.usage != widget.managerUsage) {
      return _buildForeignDeviceActions(
        device,
        isThisDeviceOperating,
        hasOtherOperation,
      );
    }

    // 根据设备状态显示不同的按钮组合
    if (device.status == CommStatus.connected) {
      return _buildConnectedDeviceActions(
          device, isThisDeviceOperating, hasOtherOperation);
    } else if (device.status == CommStatus.disconnectByRemote) {
      return _buildDisconnectedByRemoteActions(
          device, isThisDeviceOperating, hasOtherOperation);
    } else {
      // disconnectedAfterConnected 状态
      return _buildDisconnectedAfterConnectedActions(device, hasOtherOperation);
    }
  }

  // 响应式按钮布局：优先单行显示，放不下时自动换行
  Widget _buildResponsiveButtonLayout(List<Widget> buttons) {
    if (buttons.isEmpty) return const SizedBox.shrink();

    // 使用 Wrap 实现自适应布局：
    // - 优先在一行内显示所有按钮
    // - 空间不足时自动换行
    // - 按钮使用紧凑样式以节省空间
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      children: buttons,
    );
  }

  // 创建紧凑样式的按钮（用于节省空间）
  Widget _buildCompactButton({
    required VoidCallback? onPressed,
    required Color backgroundColor,
    required IconData icon,
    required String label,
    bool isLoading = false,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: const Size(0, 36),
        textStyle: const TextStyle(fontSize: 13),
      ),
      icon: isLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(icon, size: 16),
      label: Text(label),
    );
  }

  // 已连接状态的按钮组
  Widget _buildConnectedDeviceActions(
      ICommManager device, bool isThisDeviceOperating, bool hasOtherOperation) {
    final lang = context.read<DownloadLanguageProvider>();
    final recvStatus = device.recvStatus;

    final buttons = <Widget>[
      // 数据接收控制按钮
      if (recvStatus == CommDataRecvStatus.waitStart)
        _buildCompactButton(
          onPressed:
              hasActiveOperation ? null : () => _startReceivingData(device),
          backgroundColor: Colors.green,
          icon: Icons.play_arrow,
          label: lang.translate('action.start_receiving'),
          isLoading: isThisDeviceOperating,
        )
      else if (recvStatus == CommDataRecvStatus.recving)
        _buildCompactButton(
          onPressed:
              hasActiveOperation ? null : () => _pauseReceivingData(device),
          backgroundColor: Colors.orange,
          icon: Icons.pause,
          label: lang.translate('action.pause_receiving'),
          isLoading: isThisDeviceOperating,
        )
      else if (recvStatus == CommDataRecvStatus.stopped)
        _buildCompactButton(
          onPressed:
              hasActiveOperation ? null : () => _resumeReceivingData(device),
          backgroundColor: Colors.blue,
          icon: Icons.play_arrow,
          label: lang.translate('action.resume_receiving'),
          isLoading: isThisDeviceOperating,
        ),

      // 保存数据按钮（仅在暂停或接收中时显示）
      if (recvStatus == CommDataRecvStatus.recving ||
          recvStatus == CommDataRecvStatus.stopped)
        _buildCompactButton(
          onPressed: hasActiveOperation ? null : () => _saveData(device),
          backgroundColor: Colors.teal,
          icon: Icons.save,
          label: lang.translate('action.save_data'),
          isLoading: isThisDeviceOperating,
        ),

      // 断开连接按钮
      _buildCompactButton(
        onPressed:
            hasActiveOperation ? null : () => _showDisconnectDialog(device),
        backgroundColor: Colors.red,
        icon: Icons.link_off,
        label: lang.translate('scan.disconnect'),
        isLoading: isThisDeviceOperating,
      ),
    ];

    return _buildResponsiveButtonLayout(buttons);
  }

  Widget _buildForeignDeviceActions(
    ICommManager device,
    bool isThisDeviceOperating,
    bool hasOtherOperation,
  ) {
    final lang = context.read<DownloadLanguageProvider>();
    final buttons = <Widget>[
      if (device.status == CommStatus.disconnectByRemote)
        _buildCompactButton(
          onPressed: hasOtherOperation ? null : () => _reconnectDevice(device),
          backgroundColor: Colors.blue,
          icon: Icons.refresh,
          label: lang.translate('common.reconnect'),
          isLoading: isThisDeviceOperating,
        ),
      if (device.status != CommStatus.disconnectedAfterConnected)
        _buildCompactButton(
          onPressed:
              hasOtherOperation ? null : () => _showDisconnectDialog(device),
          backgroundColor: Colors.red,
          icon: Icons.link_off,
          label: lang.translate('scan.disconnect'),
          isLoading: isThisDeviceOperating,
        ),
    ];
    return _buildResponsiveButtonLayout(buttons);
  }

  // 被远程断开状态的按钮组
  Widget _buildDisconnectedByRemoteActions(
      ICommManager device, bool isThisDeviceOperating, bool hasOtherOperation) {
    final lang = context.read<DownloadLanguageProvider>();
    final processor = context.read<SimpleDataProcessor>();
    final handler = _createDataHandler(device, processor);

    final bool canSave =
        device.dataCollectionHaveSaved == false && handler.getExistData();

    final buttons = <Widget>[
      if (canSave)
        _buildCompactButton(
          onPressed: hasOtherOperation ? null : () => _saveData(device),
          backgroundColor: Colors.teal,
          icon: Icons.save,
          label: lang.translate('action.save_data'),
        ),
      _buildCompactButton(
        onPressed: hasOtherOperation ? null : () => _reconnectDevice(device),
        backgroundColor: Colors.blue,
        icon: Icons.refresh,
        label: lang.translate('common.reconnect'),
        isLoading: isThisDeviceOperating,
      ),
      // 新增：断开（移除）按钮，远程断开后若多次重连失败可手动清理
      _buildCompactButton(
        onPressed:
            hasOtherOperation ? null : () => _showDisconnectDialog(device),
        backgroundColor: Colors.red,
        icon: Icons.link_off,
        label: lang.translate('scan.disconnect'),
      ),
    ];

    return _buildResponsiveButtonLayout(buttons);
  }

  // 连接后断开状态的按钮组（只能查看，无法操作）
  Widget _buildDisconnectedAfterConnectedActions(
      ICommManager device, bool hasOtherOperation) {
    final lang = context.read<DownloadLanguageProvider>();

    return Text(
      lang.translate('scan.connection_lost'),
      style: const TextStyle(color: Colors.grey, fontSize: 12),
    );
  }

  // 数据操作方法
  Future<void> _startReceivingData(ICommManager device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final token = device;

    if (!acquireOperationLock(
      '${lang.translate('op.starting_data_recv')} ${_getDeviceDisplayName(device)}',
      token: token,
    )) {
      return;
    }

    try {
      await device.startReceivingData();
      showMessage(lang.translate('scan.start_receiving_ok'));
      refreshConnectedDevices();
    } catch (e) {
      debugPrint('[$runtimeType] Error starting data reception: $e');
      showMessage('${lang.translate('scan.start_receiving_failed')}$e');
    } finally {
      releaseOperationLock(token);
    }
  }

  Future<void> _pauseReceivingData(ICommManager device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final token = device;

    if (!acquireOperationLock(
      '${lang.translate('op.pausing_data_recv')} ${_getDeviceDisplayName(device)}',
      token: token,
    )) {
      return;
    }

    try {
      await device.pauseReceivingData();
      showMessage(lang.translate('scan.pause_receiving_ok'));
      refreshConnectedDevices();
    } catch (e) {
      debugPrint('[$runtimeType] Error pausing data reception: $e');
      showMessage('${lang.translate('scan.pause_receiving_failed')}$e');
    } finally {
      releaseOperationLock(token);
    }
  }

  Future<void> _resumeReceivingData(ICommManager device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final token = device;

    if (!acquireOperationLock(
      '${lang.translate('op.resuming_data_recv')} ${_getDeviceDisplayName(device)}',
      token: token,
    )) {
      return;
    }

    try {
      await device.resumeReceivingData();
      showMessage(lang.translate('scan.resume_receiving_ok'));
      refreshConnectedDevices();
    } catch (e) {
      debugPrint('[$runtimeType] Error resuming data reception: $e');
      showMessage('${lang.translate('scan.resume_receiving_failed')}$e');
    } finally {
      releaseOperationLock(token);
    }
  }

  Future<void> _saveData(ICommManager device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final userConfigProvider = context.read<UserConfigProvider>();
    final processor = context.read<SimpleDataProcessor>();
    final handler = _createDataHandler(device, processor);

    // 使用 handler 检查是否有数据
    if (!handler.hasDataToSave()) {
      showMessage(lang.translate('scan.no_data_to_save'));
      return;
    }

    final token = device;

    if (!acquireOperationLock(
      '${lang.translate('op.saving_data')} ${_getDeviceDisplayName(device)}',
      token: token,
    )) {
      return;
    }

    try {
      bool success =
          await onSaveDataRequest(device, processor, userConfigProvider);
      if (success) {
        device.dataCollectionHaveSaved = true;
        showMessage(lang.translate('scan.save_data_ok'));
      } else {
        showMessage(lang.translate('scan.save_data_cancelled'));
      }
    } catch (e) {
      debugPrint('[$runtimeType] Error saving data: $e');
      showMessage('${lang.translate('scan.save_data_failed')}$e');
    } finally {
      releaseOperationLock(token);
    }
  }

  Future<void> _reconnectDevice(ICommManager device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final token = device;

    if (!acquireOperationLock(
      '${lang.translate('op.reconnecting_with_name')} ${_getDeviceDisplayName(device)}',
      token: token,
    )) {
      return;
    }

    try {
      // 检查设备是否可用
      bool canReconnect = await _checkDeviceAvailability(device);
      if (!canReconnect) {
        showMessage(lang.translate('scan.device_unavailable_reconnect'));
        return;
      }

      await widget.multi.restartManager(device);
      showMessage(lang.translate('scan.reconnect_ok'));
      refreshConnectedDevices();
    } catch (e, stackTrace) {
      debugPrint('[$runtimeType] Error reconnecting: $e');
      debugPrint('[$runtimeType] StackTrace: $stackTrace');
      showMessage('${lang.translate('scan.reconnect_failed')}$e');
    } finally {
      releaseOperationLock(token);
    }
  }

  // 检查设备是否可用（子类可以重写）
  Future<bool> _checkDeviceAvailability(ICommManager device) async {
    try {
      return true;
    } catch (e) {
      debugPrint('[$runtimeType] Device availability check failed: $e');
      return false;
    }
  }

  Future<void> _disconnect(
      ICommManager device, SimpleDataProcessor processor) async {
    final token = device;
    final lang = context.read<DownloadLanguageProvider>();
    final handler = device.usage == CommManagerUsage.normalCollection ||
            device.usage == CommManagerUsage.liteCollection
        ? _createDataHandler(device, processor)
        : null;

    if (!acquireOperationLock(
      '${lang.translate('op.disconnecting_with_name')} ${_getDeviceDisplayName(device)}',
      token: token,
    )) {
      return;
    }

    try {
      await widget.multi.disconnectManager(device);

      //如果没有去保存数据
      if (handler != null && device.dataCollectionHaveSaved == false) {
        //直接执行删除
        // 使用 handler 删除未保存的数据，无需关心模式
        await handler.deleteUnsavedData();
      }

      showMessage(lang.translate('scan.disconnect_ok'));
      refreshConnectedDevices();
    } catch (e, stackTrace) {
      debugPrint('[$runtimeType] Error in _disconnect: $e');
      debugPrint('[$runtimeType] StackTrace: $stackTrace');
      showMessage('${lang.translate('scan.disconnect_failed_prefix')}$e');
    } finally {
      releaseOperationLock(token);
    }
  }

  void _showDisconnectDialog(ICommManager device) {
    final lang = context.read<DownloadLanguageProvider>();
    final processor = context.read<SimpleDataProcessor>();
    if (_mustFinishCollectionBeforeDisconnect(device)) {
      showMessage(lang.translate('lite_collection.finish_before_disconnect'));
      return;
    }
    if (device.usage != widget.managerUsage &&
        device.recvStatus != CommDataRecvStatus.waitStart) {
      showMessage(
        lang.translate('scan.finish_in_source_before_disconnect').replaceAll(
              '{source}',
              _getUsageDisplayName(device.usage, lang),
            ),
      );
      return;
    }
    // 如果正在接收数据，并且没有保存过（如果保存过因为采集的保存对象已经位1不需要重复保存），需要提示保存
    if (device.dataCollectionHaveSaved == false &&
        (device.recvStatus == CommDataRecvStatus.recving ||
            device.recvStatus == CommDataRecvStatus.stopped)) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.warning, color: Colors.orange),
              const SizedBox(width: 8),
              Text(lang.translate('scan.data_receiving_warning_title')),
            ],
          ),
          content: Text(lang.translate('scan.data_receiving_warning_content')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(lang.translate('common.cancel')),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                // 先保存数据
                await _saveData(device);
                // 然后再断开
                _disconnect(device, processor);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
              child: Text(
                lang.translate('action.save_and_disconnect'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _disconnect(device, processor);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: Text(
                lang.translate('action.disconnect_directly'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
    } else {
      // 不在接收数据，直接确认断开
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('scan.confirm_disconnect_title')),
          content: Text(
            '${lang.translate('scan.confirm_disconnect_content_prefix')} ${_getDeviceDisplayName(device)} ${lang.translate('scan.confirm_disconnect_content_suffix')}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(lang.translate('common.cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _disconnect(device, processor);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: Text(
                lang.translate('scan.disconnect'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
    }
  }

  bool _mustFinishCollectionBeforeDisconnect(ICommManager device) {
    if (device.usage == CommManagerUsage.liteCollection) {
      return device.activeRawDataCollectionRecordId?.isNotEmpty == true ||
          device.recvStatus == CommDataRecvStatus.recving;
    }
    return false;
  }

  IconData _getDeviceIcon() {
    switch (deviceType) {
      case DeviceType.mock:
        return Icons.router;
      case DeviceType.bluetoothClient:
        return Icons.bluetooth;
      case DeviceType.serial:
        return Icons.usb;
      default:
        return Icons.device_unknown;
    }
  }

  Color _getStatusColor(CommStatus status) {
    switch (status) {
      case CommStatus.connected:
        return Colors.green;
      case CommStatus.disconnectByRemote:
        return Colors.orange;
      case CommStatus.disconnectedAfterConnected:
        return Colors.red;
    }
  }

  String _getStatusText(CommStatus status) {
    final lang = context.read<DownloadLanguageProvider>();
    switch (status) {
      case CommStatus.connected:
        return lang.translate('status.connected');
      case CommStatus.disconnectByRemote:
        return lang.translate('status.disconnected_by_remote');
      case CommStatus.disconnectedAfterConnected:
        return lang.translate('status.disconnected');
    }
  }

  Color _getRecvStatusColor(CommDataRecvStatus status) {
    switch (status) {
      case CommDataRecvStatus.waitStart:
        return Colors.grey;
      case CommDataRecvStatus.recving:
        return Colors.green;
      case CommDataRecvStatus.stopped:
        return Colors.orange;
    }
  }

  String _getRecvStatusText(CommDataRecvStatus status) {
    final lang = context.read<DownloadLanguageProvider>();
    switch (status) {
      case CommDataRecvStatus.waitStart:
        return lang.translate('recv_status.wait_start');
      case CommDataRecvStatus.recving:
        return lang.translate('recv_status.receiving');
      case CommDataRecvStatus.stopped:
        return lang.translate('recv_status.paused');
    }
  }

  @protected
  void refreshConnectedDevices() {
    debugPrint('[$runtimeType] refreshConnectedDevices 开始');
    try {
      final connectedList = widget.multi.getManager(
        deviceType,
        CommStatus.connected,
      );
      final disconnectedByRemoteList = widget.multi.getManager(
        deviceType,
        CommStatus.disconnectByRemote,
      );
      final disconnectedAfterConnectedList = widget.multi.getManager(
        deviceType,
        CommStatus.disconnectedAfterConnected,
      );

      setState(() {
        connectedDevices = [
          ...connectedList,
          ...disconnectedByRemoteList,
          ...disconnectedAfterConnectedList,
        ];
      });

      // 新增逻辑：更新 RunningSectionProvider 中的连接状态标记
      _updateConnectionStatusProvider();

      _attachAllManagers();

      debugPrint(
        '[$runtimeType] refreshConnectedDevices 完成，当前列表: ${connectedDevices.length} 个设备',
      );
    } catch (e, stackTrace) {
      debugPrint('[$runtimeType] Error in refreshConnectedDevices: $e');
      debugPrint('[$runtimeType] StackTrace: $stackTrace');
      final lang = context.read<DownloadLanguageProvider>();
      showMessage('${lang.translate('scan.refresh_list_failed_prefix')}$e');
    }
  }

  /// 新增：更新全局的设备连接状态
  void _updateConnectionStatusProvider() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 检查是否存在任何“活动”连接（已连接或可重连的远程断开）
      final hasActiveConnections = getConnectedDevicesQty() > 0;
      context
          .read<RunningSectionProvider>()
          .setHasConnectedDevices(hasActiveConnections);
    });
  }

  @protected
  void showMessageBottom(String msg) {
    debugPrint('[$runtimeType] Message: $msg');
    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(msg), duration: const Duration(milliseconds: 1500)),
      );
    }
  }

  @protected
  void showMessage(String msg) {
    debugPrint('[$runtimeType] Message: $msg');
    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 1)),
      );
    }
  }

  String _getDeviceDisplayName(ICommManager manager) {
    final config = context.read<DownloadConfigProvider>();
    try {
      var vDeviceCode = manager.getConfigDeviceCode();
      if (vDeviceCode >= 0) {
        //去配置里面获取这个设备
        var vFindConfig = config.currentSettingsConfigData.deviceList
            .firstWhereOrNull((element) => element.deviceCode == vDeviceCode);
        if (vFindConfig != null) {
          return vFindConfig.deviceName;
        }
      }
      return manager.getShowName();
    } catch (e) {
      debugPrint('[$runtimeType] Error getting device name: $e');
      return manager.getShowName();
    }
  }

  String _getUsageDisplayName(
    CommManagerUsage usage,
    DownloadLanguageProvider lang,
  ) {
    switch (usage) {
      case CommManagerUsage.monitorBoardLocal:
        return lang.translate('mb.local_connection');
      case CommManagerUsage.inspection:
        return lang.translate('inspection');
      case CommManagerUsage.liteCollection:
        return lang.translate('lite_collection');
      case CommManagerUsage.normalCollection:
        return lang.translate('data_collection.record_type');
    }
  }

  void _attachManager(ICommManager mgr) {
    if (_mgrSubs.containsKey(mgr)) return;
    try {
      final any = mgr;
      final stream = (any is GenericCommManager) ? any.connectionEvents : null;
      if (stream == null) return;

      final sub = stream.listen(
        (ConnectionEvent ev) {
          try {
            if (!mounted) return; // 第一重保护
            final lang = context.read<DownloadLanguageProvider>();
            debugPrint(
              '[_attachManager] 收到连接事件: connected=${ev.connected}, device=${_getDeviceDisplayName(mgr)}',
            );

            if (ev.connected) {
              // 连接成功：立即刷新设备列表
              debugPrint('[_attachManager] 设备已连接，刷新列表');
              refreshConnectedDevices();
              showMessage(
                '${_getDeviceDisplayName(mgr)} ${lang.translate('scan.connected')}',
              );
            } else if (!ev.connected) {
              // 断开连接：刷新设备列表
              debugPrint('[_attachManager] 设备已断开，刷新列表');
              refreshConnectedDevices();

              if (ev.disconnectByRemote == true) {
                // 远端主动断开，弹窗提示
                if (_isShowingRemoteDisconnectDialog) return;
                if (!mounted) return; // 再次确认
                _isShowingRemoteDisconnectDialog = true;

                final ctx = context; // 缓存当前上下文
                // 放到下一帧执行，避免与当前回调/刷新竞争
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) {
                    _isShowingRemoteDisconnectDialog = false;
                    return;
                  }
                  showDialog(
                    context: ctx,
                    useRootNavigator: true,
                    builder: (dialogCtx) => AlertDialog(
                      title: Row(
                        children: [
                          const Icon(Icons.warning, color: Colors.orange),
                          const SizedBox(width: 8),
                          Text(lang.translate('scan.remote_disconnected')),
                        ],
                      ),
                      content: Text(
                        '${lang.translate('scan.device_disconnected_by_remote_prefix')}${_getDeviceDisplayName(mgr)}${lang.translate('scan.device_disconnected_by_remote_suffix')}',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(
                            dialogCtx,
                            rootNavigator: true,
                          ).pop(),
                          child: Text(lang.translate('common.ok')),
                        ),
                      ],
                    ),
                  ).whenComplete(() {
                    // 弹窗关闭后重置标记
                    _isShowingRemoteDisconnectDialog = false;
                  });
                });
              } else {
                // 被动断开但非远端，轻提示
                showMessage(
                  '${_getDeviceDisplayName(mgr)} ${lang.translate('scan.disconnected')}',
                );
              }
            }
          } catch (e) {
            debugPrint('[_attachManager] event handling error: $e');
          }
        },
        onError: (e) {
          debugPrint('[_attachManager] event error: $e');
        },
      );
      _mgrSubs[mgr] = sub;
      debugPrint('[_attachManager] 订阅成功: ${_getDeviceDisplayName(mgr)}');
    } catch (e) {
      debugPrint('[_attachManager] attach failed: $e');
    }
  }

  void _detachManager(ICommManager mgr) {
    _mgrSubs.remove(mgr)?.cancel();
  }

  void _attachAllManagers() {
    final current = connectedDevices;
    for (final m in current) {
      _attachManager(m);
    }
    final removed = _mgrSubs.keys.where((k) => !current.contains(k)).toList();
    for (final r in removed) {
      _detachManager(r);
    }
  }
}
