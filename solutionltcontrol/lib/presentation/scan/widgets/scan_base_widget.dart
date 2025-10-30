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
  // 订阅管理：只订阅实现了 connectionEvents 的 GenericCommManager
  final Map<ICommManager, StreamSubscription<ConnectionEvent>> _mgrSubs = {};

  /// 记录当前是否有设备（key）处于操作中，true 表示正在执行耗时操作，UI 会据此禁用按钮
  final Map<ICommManager, bool> _operatingDevices = {};
  // 当前是否存在全局互斥操作（如“正在断开设备 A”），用来阻止其他设备同时触发相似操作
  Object? _currentOperationToken;
  // 当前互斥操作的文字描述，会在顶部横幅中提示用户
  String? _currentOperationLabel;
  // 防御性定时器：若某个操作超过指定时长未释放，会自动提示并清理锁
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
    print('[$runtimeType] build called, errorMessage: $_errorMessage');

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
              flex: 1,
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
    // 构建“操作中提示横幅”，若返回 null 表示目前没有全局互斥操作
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
                onPressed: () {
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
          // 构建“操作中提示横幅”，若返回 null 表示目前没有全局互斥操作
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
                      final isOperating = _operatingDevices[device] ?? false;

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
                          trailing: _buildDeviceActions(device, isOperating),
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
              '正在执行：$_currentOperationLabel，请稍候...',
              style: const TextStyle(color: Colors.orange),
            ),
          ),
        ],
      ),
    );
  }

  /// 申请全局操作锁。
  /// - label：当前操作的文字描述
  /// - token：标识具体设备或操作的唯一对象
  /// 若已有其他操作占用锁，会提示用户并返回 false。
  @protected
  bool acquireOperationLock(
    String label, {
    required Object token,
    Duration timeout = const Duration(seconds: 30),
  }) {
    if (!mounted) return false;

    if (_currentOperationToken != null && _currentOperationToken != token) {
      showMessage('当前正在执行“$_currentOperationLabel”，请稍后再试');
      return false;
    }

    _currentOperationToken = token;
    _currentOperationLabel = label;
    _operationTimeoutTimer?.cancel();
    _operationTimeoutTimer = Timer(timeout, () {
      if (_currentOperationToken == token) {
        final message = '操作“$_currentOperationLabel”超时，请重试';
        showMessage(message);
        releaseOperationLock(token);
      }
    });

    setState(() {});
    return true;
  }

  /// 释放全局操作锁。
  /// 只有持有锁的 token 才能释放；释放后会触发界面刷新以隐藏横幅。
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

  /// 当前是否存在全局互斥操作。
  @protected
  bool get hasActiveOperation => _currentOperationToken != null;

  /// 判断给定 token 是否为当前互斥锁的持有者。
  @protected
  bool isOperationOwnedBy(Object token) => _currentOperationToken == token;

  Widget _buildDeviceActions(ICommManager device, bool isOperating) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 暂停/重连按钮
        if (device.status == CommStatus.connected ||
            device.status == CommStatus.stoped)
          ElevatedButton(
            onPressed: isOperating ? null : () => _toggleConnection(device),
            style: ElevatedButton.styleFrom(
              backgroundColor: device.status == CommStatus.connected
                  ? Colors.orange
                  : Colors.blue,
              foregroundColor: Colors.white,
            ),
            child: isOperating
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
          onPressed: isOperating ? null : () => _showDisconnectDialog(device),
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
    // 防止重复点击
    if (_operatingDevices[device] == true) {
      showMessage("操作进行中，请稍候...");
      return;
    }

    // 使用设备实例作为互斥锁 token；操作文本用于横幅展示
    final token = device;
    final actionLabel = device.status == CommStatus.connected
        ? "暂停 ${_getDeviceDisplayName(device)}"
        : "重连 ${_getDeviceDisplayName(device)}";

    // 如果 acquire 失败说明已有其他操作占用互斥锁
    if (!acquireOperationLock(actionLabel, token: token)) {
      return;
    }

    setState(() {
      _operatingDevices[device] = true;
    });
    // 让一次事件循环/帧得以绘制（短延迟即可）
    await Future.delayed(const Duration(milliseconds: 50));

    try {
      if (device.status == CommStatus.connected) {
        showMessage("正在暂停连接...");
        //暂停连接只是标记状态
        await widget.multi.stopManager(device);
      } else if (device.status == CommStatus.stoped) {
        // 重新连接 - 需要检查连接状态
        showMessage("正在重新连接...");

        try {
          // 先检查设备是否仍然可用
          bool canReconnect = await _checkDeviceAvailability(device);

          if (!canReconnect) {
            showMessage("设备不可用，无法重连。请检查设备状态。");
            print('[$runtimeType] Device not available for reconnection');
            return;
          }

          // 尝试重新连接
          await widget.multi.restartManager(device);
          print('[$runtimeType] Device reconnected successfully');
          showMessage("重新连接成功");
        } catch (e) {
          print('[$runtimeType] Reconnection failed: $e');
          showMessage("重新连接失败: $e\n请检查设备是否可用");

          // 显示详细错误对话框
          if (mounted) {
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.error_outline, color: Colors.red),
                    SizedBox(width: 8),
                    Text("重连失败"),
                  ],
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("无法重新连接到设备。可能的原因："),
                    const SizedBox(height: 8),
                    const Text("• 设备已断开或超出范围"),
                    const Text("• 设备已关闭或电量不足"),
                    const Text("• 网络连接异常"),
                    const SizedBox(height: 12),
                    Text(
                      "错误详情: $e",
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text("确定"),
                  ),
                ],
              ),
            );
          }
        }
      }
    } catch (e, stackTrace) {
      print('[$runtimeType] Error in _toggleConnection: $e');
      print('[$runtimeType] StackTrace: $stackTrace');
      showMessage("操作失败: $e");
    } finally {
      if (mounted) {
        setState(() {
          _operatingDevices[device] = false;
        });
        refreshConnectedDevices();
      }
    }
  }

  // 检查设备是否可用（子类可以重写以实现特定逻辑）
  Future<bool> _checkDeviceAvailability(ICommManager device) async {
    // 基础检查 - 子类可以重写实现更具体的检查
    try {
      // 这里可以添加具体的设备可用性检查逻辑
      return true;
    } catch (e) {
      print('[$runtimeType] Device availability check failed: $e');
      return false;
    }
  }

  Future<void> _disconnect(ICommManager device) async {
    final token = device;

    // 申请互斥锁，确保断开过程中没有其他设备触发操作
    if (!acquireOperationLock(
      "断开 ${_getDeviceDisplayName(device)}",
      token: token,
    )) {
      return;
    }

    setState(() {
      _operatingDevices[device] = true;
    });

    try {
      showMessage("正在断开连接...");
      await widget.multi.disconnectManager(device);
      print('[$runtimeType] Device disconnected successfully');
      showMessage("断开连接成功");
      refreshConnectedDevices();
    } catch (e, stackTrace) {
      print('[$runtimeType] Error in _disconnect: $e');
      print('[$runtimeType] StackTrace: $stackTrace');
      showMessage("断开连接失败: $e");
    } finally {
      if (mounted) {
        setState(() {
          _operatingDevices.remove(device);
        });
      }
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
            child: const Text("断开"),
          ),
        ],
      ),
    );
  }

  @protected
  void refreshConnectedDevices() {
    print('[$runtimeType] _refreshConnectedDevices called');
    try {
      final connectedList = widget.multi.getManager(
        deviceType,
        CommStatus.connected,
      );
      final stoppedList = widget.multi.getManager(
        deviceType,
        CommStatus.stoped,
      );

      print('[$runtimeType] Found ${connectedList.length} connected devices');
      print('[$runtimeType] Found ${stoppedList.length} stopped devices');

      setState(() {
        connectedDevices = [...connectedList, ...stoppedList];
      });

      // 刷新后同步订阅（新增的 attach，移除不再存在的）
      _attachAllManagers();
    } catch (e, stackTrace) {
      print('[$runtimeType] Error in _refreshConnectedDevices: $e');
      print('[$runtimeType] StackTrace: $stackTrace');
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
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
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

  //处理主动断开相关的UI逻辑弹框
  // 将指定 manager 的 connectionEvents 订阅并转发到 UI 处理
  // ...existing code...
  void _attachManager(ICommManager mgr) {
    if (_mgrSubs.containsKey(mgr)) return;
    try {
      final any = mgr;
      final stream = (any is GenericCommManager) ? any.connectionEvents : null;
      if (stream == null) return;

      final sub = stream.listen(
        (ConnectionEvent ev) {
          try {
            // 无论连接还是断开，都刷新设备列表和 UI（会触发 build，更新按钮文本等）
            if (mounted) {
              // refreshConnectedDevices 内部会调用 setState 并同步订阅关系
              setConnected(mgr);
              refreshConnectedDevices();
            }

            // 额外提示：连接成功或被动断开
            if (ev.connected && mounted) {
              showMessage('${_getDeviceDisplayName(mgr)} 已连接');
            } else if (!ev.connected && mounted) {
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
                // 被动断开但非远端，可做轻提示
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
    } catch (e) {
      debugPrint('[_attachManager] attach failed: $e');
    }
  }
  // ...existing code...

  void setConnected(ICommManager mgr);

  // 取消订阅指定 manager
  void _detachManager(ICommManager mgr) {
    _mgrSubs.remove(mgr)?.cancel();
  }

  // 对比当前列表与订阅列表：新增 attach，已移除 detach
  void _attachAllManagers() {
    final current = connectedDevices;
    // attach 新的
    for (final m in current) {
      _attachManager(m);
    }
    // detach 已移除的
    final removed = _mgrSubs.keys.where((k) => !current.contains(k)).toList();
    for (final r in removed) {
      _detachManager(r);
    }
  }
}
