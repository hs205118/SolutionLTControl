import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
import 'package:provider/provider.dart';

// 基类抽象 Widget
abstract class ScanBaseWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanBaseWidget({super.key, required this.multi});
}

// 基类 State
abstract class ScanBaseWidgetState<T extends ScanBaseWidget> extends State<T> {
  late List<ICommManager> _connectedDevices;
  final Map<ICommManager, bool> _operatingDevices = {};

  @override
  void initState() {
    super.initState();
    refreshConnectedDevices();
  }

  // 子类需要实现的抽象方法
  DeviceType get deviceType;
  Widget buildScanningWidget(BuildContext context);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // 已连接设备列表 - 在顶部
          Expanded(flex: 1, child: _buildConnectedDevicesList()),

          const Divider(height: 1),

          // 扫描/连接界面 - 在底部
          Expanded(flex: 2, child: buildScanningWidget(context)),
        ],
      ),
    );
  }

  Widget _buildConnectedDevicesList() {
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
                onPressed: refreshConnectedDevices,
                tooltip: "刷新列表",
              ),
            ],
          ),
          const SizedBox(height: 12),

          Expanded(
            child: _connectedDevices.isEmpty
                ? const Center(
                    child: Text(
                      "暂无已连接的设备",
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  )
                : ListView.builder(
                    itemCount: _connectedDevices.length,
                    itemBuilder: (context, index) {
                      final device = _connectedDevices[index];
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

  Widget _buildDeviceActions(ICommManager device, bool isOperating) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 暂停/连接按钮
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
        return "已连接";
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
    setState(() {
      _operatingDevices[device] = true;
    });

    try {
      if (device.status == CommStatus.connected) {
        // 暂停连接
        await widget.multi.stopManager(device);
        showMessage("设备已暂停");
      } else if (device.status == CommStatus.stoped) {
        // 重新连接
        try {
          await widget.multi.startManager(device);
          showMessage("重新连接成功");
        } catch (e) {
          showMessage("重新连接失败: $e");
          // 连接失败后设备状态可能变为断开状态
        }
      }
    } catch (e) {
      showMessage("操作失败: $e");
    } finally {
      setState(() {
        _operatingDevices[device] = false;
      });
      refreshConnectedDevices();
    }
  }

  Future<void> _disconnect(ICommManager device) async {
    setState(() {
      _operatingDevices[device] = true;
    });

    try {
      await widget.multi.disconnectManager(device);
      showMessage("断开连接成功");
      refreshConnectedDevices();
    } catch (e) {
      showMessage("断开连接失败: $e");
    } finally {
      setState(() {
        _operatingDevices.remove(device);
      });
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
    setState(() {
      _connectedDevices = widget.multi.getManager(
        deviceType,
        CommStatus.connected,
      );
      // 同时获取已暂停的设备
      _connectedDevices.addAll(
        widget.multi.getManager(deviceType, CommStatus.stoped),
      );
    });
  }

  @protected
  void showMessage(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  String _getDeviceDisplayName(ICommManager manager) {
    return manager.getDeviceName() ?? "NoName";
  }
}
