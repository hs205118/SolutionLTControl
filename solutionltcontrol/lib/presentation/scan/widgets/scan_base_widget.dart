import 'dart:async';

import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../data/datasources/communication/connection.dart';
import '../../../../data/datasources/communication/datasource_communication_base.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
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

  @override
  void initState() {
    super.initState();
    try {
      refreshConnectedDevices();
    } catch (e) {
      setState(() {
        _errorMessage = '初始化失败: $e';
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
    // 如果有错误，显示错误页面
    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('错误'), backgroundColor: Colors.red),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  '页面加载失败',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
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
                        _errorMessage = '重试失败: $e';
                      });
                    }
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试'),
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
                    print('[$runtimeType] Error in buildScanningWidget: $e');
                    print('[$runtimeType] StackTrace: $stackTrace');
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
                            const Text('扫描界面加载失败'),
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

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "已连接的设备",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: hasActiveOperation
                    ? null
                    : () {
                        try {
                          refreshConnectedDevices();
                          showMessage("列表已刷新");
                        } catch (e) {
                          showMessage("刷新失败: $e");
                        }
                      },
                tooltip: "刷新列表",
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
                ? const Center(
                    child: Text(
                      "暂无已连接的设备",
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  )
                : ListView.builder(
                    itemCount: connectedDevices.length,
                    itemBuilder: (context, index) {
                      final device = connectedDevices[index];
                      final isThisDeviceOperating = isOperationOwnedBy(device);

                      return Card(
                        child: ListTile(
                          leading: Icon(
                            _getDeviceIcon(),
                            color: _getStatusColor(device.status),
                          ),
                          title: Text(_getDeviceDisplayName(device)),
                          subtitle: Text(
                            "状态: ${_getStatusText(device.status)}",
                            style: TextStyle(
                              color: _getStatusColor(device.status),
                            ),
                          ),
                          trailing: _buildDeviceActions(
                            device,
                            isThisDeviceOperating,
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

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.withOpacity(0.4)),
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
              '$_currentOperationLabel，请稍候...',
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

    if (_currentOperationToken != null && _currentOperationToken != token) {
      showMessage('正在执行"$_currentOperationLabel"，请稍后再试');
      return false;
    }

    _currentOperationToken = token;
    _currentOperationLabel = label;
    _operationTimeoutTimer?.cancel();
    _operationTimeoutTimer = Timer(timeout, () {
      if (mounted && _currentOperationToken == token) {
        showMessage('操作"$_currentOperationLabel"超时，已自动取消');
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

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 暂停/重连按钮
        if (device.status == CommStatus.connected ||
            device.status == CommStatus.stoped)
          ElevatedButton(
            onPressed: hasOtherOperation
                ? null
                : () => _toggleConnection(device),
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
          onPressed: hasOtherOperation
              ? null
              : () => _showDisconnectDialog(device),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: const Text("断开"),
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
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(CommStatus status) {
    switch (status) {
      case CommStatus.connected:
        return "运行中";
      case CommStatus.stoped:
        return "已暂停";
      case CommStatus.disconnectedAfterConnected:
        return "连接断开";
      default:
        return "未知状态";
    }
  }

  String _getToggleButtonText(ICommManager device) {
    switch (device.status) {
      case CommStatus.connected:
        return "暂停";
      case CommStatus.stoped:
        return "重连";
      default:
        return "连接";
    }
  }

  Future<void> _toggleConnection(ICommManager device) async {
    final token = device;
    final actionLabel = device.status == CommStatus.connected
        ? "正在暂停 ${_getDeviceDisplayName(device)}"
        : "正在重连 ${_getDeviceDisplayName(device)}";

    if (!acquireOperationLock(actionLabel, token: token)) {
      return;
    }

    try {
      if (device.status == CommStatus.connected) {
        await widget.multi.stopManager(device);
        showMessage("已暂停连接");
      } else if (device.status == CommStatus.stoped) {
        // 检查设备是否可用
        bool canReconnect = await _checkDeviceAvailability(device);
        if (!canReconnect) {
          showMessage("设备不可用，无法重连");
          return;
        }

        await widget.multi.restartManager(device);
        showMessage("重新连接成功");
      }
    } catch (e, stackTrace) {
      print('[$runtimeType] Error in _toggleConnection: $e');
      print('[$runtimeType] StackTrace: $stackTrace');
      showMessage("操作失败: $e");

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.error_outline, color: Colors.red),
                SizedBox(width: 8),
                Text("操作失败"),
              ],
            ),
            content: Text("无法完成操作: $e"),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text("确定"),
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
      print('[$runtimeType] Device availability check failed: $e');
      return false;
    }
  }

  Future<void> _disconnect(ICommManager device) async {
    final token = device;

    if (!acquireOperationLock(
      "正在断开 ${_getDeviceDisplayName(device)}",
      token: token,
    )) {
      return;
    }

    try {
      await widget.multi.disconnectManager(device);
      showMessage("断开连接成功");
      refreshConnectedDevices();
    } catch (e, stackTrace) {
      print('[$runtimeType] Error in _disconnect: $e');
      print('[$runtimeType] StackTrace: $stackTrace');
      showMessage("断开连接失败: $e");
    } finally {
      releaseOperationLock(token);
    }
  }

  void _showDisconnectDialog(ICommManager device) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("确认断开连接"),
        content: Text("确定要断开与 ${_getDeviceDisplayName(device)} 的连接吗？"),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("取消"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _disconnect(device);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text("断开", style: TextStyle(color: Colors.white)),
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
      showMessage("刷新设备列表失败: $e");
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
    try {
      return manager.getDeviceName() ?? "未命名设备";
    } catch (e) {
      print('[$runtimeType] Error getting device name: $e');
      return "未知设备";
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
            if (!mounted) return;

            debugPrint(
              '[_attachManager] 收到连接事件: connected=${ev.connected}, device=${_getDeviceDisplayName(mgr)}',
            );

            setConnected(mgr);

            if (ev.connected) {
              // 连接成功：立即刷新设备列表
              debugPrint('[_attachManager] 设备已连接，刷新列表');
              refreshConnectedDevices();
              showMessage('${_getDeviceDisplayName(mgr)} 已连接');
            } else if (!ev.connected) {
              // 断开连接：刷新设备列表
              debugPrint('[_attachManager] 设备已断开，刷新列表');
              refreshConnectedDevices();

              if (ev.disconnectByRemote == true) {
                // 远端主动断开，弹窗提示
                showDialog(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('连接已断开'),
                    content: Text('设备已主动断开：${_getDeviceDisplayName(mgr)}'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('确定'),
                      ),
                    ],
                  ),
                );
              } else {
                // 被动断开但非远端，轻提示
                showMessage('${_getDeviceDisplayName(mgr)} 连接已断开');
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
