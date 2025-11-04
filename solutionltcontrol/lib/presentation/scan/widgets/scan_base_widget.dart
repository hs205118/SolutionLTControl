// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/core/utils/exten_utils.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../data/datasources/communication/connection.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:provider/provider.dart';

// 基类抽象 Widget
abstract class ScanBaseWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanBaseWidget({super.key, required this.multi});
}

// 基类 State
abstract class ScanBaseWidgetState<T extends ScanBaseWidget> extends State<T> {
  @protected
  late List<ICommManager> connectedDevices;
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
        final lang = context.watch<DownloadLanguageProvider>();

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

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    // 如果有错误，显示错误页面
    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(lang.translate('common.error_title')),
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

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // 已连接设备列表 - 在顶部
            Expanded(flex: 1, child: _buildConnectedDevicesList()),

            const Divider(height: 1, thickness: 2),

            // 扫描/连接界面 - 在底部
            Expanded(
              flex: 2,
              child: Builder(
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
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectedDevicesList() {
    final operationBanner = _buildOperationBanner();
    final lang = context.watch<DownloadLanguageProvider>();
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
            child: connectedDevices.isEmpty
                ? Center(
                    child: Text(
                      lang.translate('scan.no_connected_devices'),
                      style: const TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  )
                : ListView.builder(
                    itemCount: connectedDevices.length,
                    itemBuilder: (context, index) {
                      final device = connectedDevices[index];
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
                                        // 名称 + 状态（同一行，省略号）
                                        Tooltip(
                                          message:
                                              '${_getDeviceDisplayName(device)} • ${lang.translate('scan.status')}: ${_getStatusText(device.status)}',
                                          child: Text.rich(
                                            TextSpan(
                                              children: [
                                                TextSpan(
                                                  text: _getDeviceDisplayName(
                                                      device),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                                const TextSpan(text: '  •  '),
                                                TextSpan(
                                                  text:
                                                      "${lang.translate('scan.status')}: ${_getStatusText(device.status)}",
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                          color:
                                                              _getStatusColor(
                                                                  device
                                                                      .status)),
                                                ),
                                              ],
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            softWrap: false,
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
    // 如果有其他设备在操作，则禁用所有按钮
    final hasOtherOperation = hasActiveOperation && !isThisDeviceOperating;
    final lang = context.read<DownloadLanguageProvider>();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 暂停/重连按钮
        if (device.status == CommStatus.connected ||
            device.status == CommStatus.stoped)
          ElevatedButton(
            onPressed:
                hasOtherOperation ? null : () => _toggleConnection(device),
            style: ElevatedButton.styleFrom(
              backgroundColor: device.status == CommStatus.connected
                  ? Colors.orange
                  : Colors.blue,
              foregroundColor: Colors.white,
            ),
            child: isThisDeviceOperating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_getToggleButtonText(device)),
          ),

        const SizedBox(width: 8),

        // 断开按钮
        ElevatedButton(
          onPressed:
              hasOtherOperation ? null : () => _showDisconnectDialog(device),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: Text(lang.translate('scan.disconnect')),
        ),
      ],
    );
  }

  IconData _getDeviceIcon() {
    switch (deviceType) {
      case DeviceType.mock:
        return Icons.router;
      case DeviceType.bluetoothClient:
        return Icons.bluetooth;
      default:
        return Icons.device_unknown;
    }
  }

  Color _getStatusColor(CommStatus status) {
    switch (status) {
      case CommStatus.connected:
        return Colors.green;
      case CommStatus.stoped:
        return Colors.orange;
      case CommStatus.disconnectedAfterConnected:
        return Colors.red;
    }
  }

  String _getStatusText(CommStatus status) {
    final lang = context.read<DownloadLanguageProvider>();
    switch (status) {
      case CommStatus.connected:
        return lang.translate('status.running');
      case CommStatus.stoped:
        return lang.translate('status.paused');
      case CommStatus.disconnectedAfterConnected:
        return lang.translate('status.disconnected');
    }
  }

  String _getToggleButtonText(ICommManager device) {
    final lang = context.read<DownloadLanguageProvider>();
    switch (device.status) {
      case CommStatus.connected:
        return lang.translate('action.pause');
      case CommStatus.stoped:
        return lang.translate('action.reconnect');
      default:
        return lang.translate('action.connect');
    }
  }

  Future<void> _toggleConnection(ICommManager device) async {
    final lang = context.read<DownloadLanguageProvider>();
    final token = device;
    final actionLabel = device.status == CommStatus.connected
        ? '${lang.translate('op.pausing_with_name')} ${_getDeviceDisplayName(device)}'
        : '${lang.translate('op.reconnecting_with_name')} ${_getDeviceDisplayName(device)}';

    if (!acquireOperationLock(actionLabel, token: token)) {
      return;
    }

    try {
      if (device.status == CommStatus.connected) {
        await widget.multi.stopManager(device);
        showMessage(lang.translate('scan.paused_ok'));
      } else if (device.status == CommStatus.stoped) {
        // 检查设备是否可用
        bool canReconnect = await _checkDeviceAvailability(device);
        if (!canReconnect) {
          showMessage(lang.translate('scan.device_unavailable_reconnect'));
          return;
        }

        await widget.multi.restartManager(device);
        showMessage(lang.translate('scan.reconnect_ok'));
      }
    } catch (e, stackTrace) {
      debugPrint('[$runtimeType] Error in _toggleConnection: $e');
      debugPrint('[$runtimeType] StackTrace: $stackTrace');
      showMessage('${lang.translate('common.operation_failed_prefix')}$e');

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.red),
                const SizedBox(width: 8),
                Text(lang.translate('common.operation_failed')),
              ],
            ),
            content: Text(
              '${lang.translate('common.cannot_complete_prefix')}$e',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(lang.translate('common.ok')),
              ),
            ],
          ),
        );
      }
    } finally {
      releaseOperationLock(token);
      if (mounted) {
        refreshConnectedDevices();
      }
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

  Future<void> _disconnect(ICommManager device) async {
    final token = device;
    final lang = context.read<DownloadLanguageProvider>();
    if (!acquireOperationLock(
      '${lang.translate('op.disconnecting_with_name')} ${_getDeviceDisplayName(device)}',
      token: token,
    )) {
      return;
    }

    try {
      await widget.multi.disconnectManager(device);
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
              _disconnect(device);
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

  @protected
  void refreshConnectedDevices() {
    debugPrint('[$runtimeType] refreshConnectedDevices 开始');
    try {
      final connectedList = widget.multi.getManager(
        deviceType,
        CommStatus.connected,
      );
      final stoppedList = widget.multi.getManager(
        deviceType,
        CommStatus.stoped,
      );

      debugPrint('[$runtimeType] 找到 ${connectedList.length} 个已连接设备');
      debugPrint('[$runtimeType] 找到 ${stoppedList.length} 个已暂停设备');

      setState(() {
        connectedDevices = [...connectedList, ...stoppedList];
      });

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

  @protected
  void showMessageBottom(String msg) {
    debugPrint('[$runtimeType] Message: $msg');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
      );
    }
  }

  @protected
  void showMessage(String msg) {
    debugPrint('[$runtimeType] Message: $msg');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
    }
  }

  String _getDeviceDisplayName(ICommManager manager) {
    final lang = context.read<DownloadLanguageProvider>();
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
      return lang.translate('scan.unknown_device');
    } catch (e) {
      debugPrint('[$runtimeType] Error getting device name: $e');
      return lang.translate('scan.unknown_device');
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

            setConnected(mgr);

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
                // 远端主动断开，使用更安全的弹窗写法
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
                      title: Text(lang.translate('scan.disconnected')),
                      content: Text(
                        '${lang.translate('scan.device_disconnected_by_remote_prefix')}${_getDeviceDisplayName(mgr)}',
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

  void setConnected(ICommManager mgr);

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
