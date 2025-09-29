import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
import 'package:provider/provider.dart';

// 模拟设备扫描组件
class ScanBaseWidget extends StatefulWidget {
  final MultiCommManager multi;
  final DeviceType deviceType;

  const ScanBaseWidget({
    super.key,
    required this.multi,
    required this.deviceType,
  });

  @override
  State<ScanBaseWidget> createState() => _ScanBaseWidgetState();
}

class _ScanBaseWidgetState extends State<ScanBaseWidget> {
  ///当前类型已经连接了的设备
  late List<ICommManager> _networkDevices;

  DeviceConfig? selectedDeviceConfig;
  UnitConfig? selectedUnitConfig;

  bool _isConnecting = false;

  @override
  void initState() {
    super.initState();
    // 初始化时取一次
    _networkDevices = widget.multi.managers
        .where(
          (manager) =>
              manager.getDeviceType() == widget.deviceType &&
              //只有明确断开了的设备（用户手动断开），才不显示
              manager.status != CommStatus.disconnectedAfterConnected,
        )
        .toList();
  }

  //开始绘制UI
  @override
  Widget build(BuildContext context) {
    final settingsConfig = context.watch<ConfigProvider>();

    return Scaffold(
      //appBar: AppBar(title: const Text("网络连接")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildConnectedList(),
            const SizedBox(height: 24),
            const Divider(),
          ],
        ),
      ),
    );
  }

  // 构建设备列表（单独作为一个 Widget 返回，放在 Expanded 中）
  Widget _buildConnectedList() {
    if (_networkDevices.isEmpty) {
      return const Center(
        child: Text(
          "暂无已连接的设备",
          style: TextStyle(color: Colors.grey, fontSize: 16),
        ),
      );
    }

    return ListView.builder(
      itemCount: _networkDevices.length,
      itemBuilder: (context, index) {
        final device = _networkDevices[index];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.router, color: Colors.green),
            title: Text(_getDeviceDisplayName(device)),
            subtitle: Text(
              "状态: ", // 根据需要可显示更多状态信息
              style: TextStyle(color: Colors.green),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton(
                  onPressed: () => _startStopConnect(device),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(_getStartStopButtonText(device)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _showDisconnectDialog(device),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("断开"),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget buildWaitConnectDeviceList() {
    return ListView.builder(
      itemCount: 0,
      itemBuilder: (context, index) {
        final device = null;
        return Card(
          child: ListTile(
            leading: const Icon(Icons.router, color: Colors.grey),
            title: Text("No Device"),
            subtitle: Text(
              "状态: 未连接", // 根据需要可显示更多状态信息
              style: TextStyle(color: Colors.grey),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton(
                  onPressed: null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey,
                    foregroundColor: Colors.white,
                  ),
                  child: Text("连接"),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("断开"),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _getStartStopButtonText(ICommManager manager) {
    switch (manager.status) {
      case CommStatus.connected:
        return "暂停";
      case CommStatus.stoped:
        return "连接";
      case CommStatus.disconnectedAfterConnected:
        return "已断开";
      default:
        return "未知状态";
    }
  }

  Future<void> _connect() async {
    if (selectedDeviceConfig == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("请选择设备类型")));
      return;
    }

    if (selectedUnitConfig == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("请选择单位配置")));
      return;
    }

    setState(() {
      _isConnecting = true;
    });

    try {
      final newManager = GenericCommManager(
        type: DeviceType.mock,
        config: {
          'interval': 1000,
          "deviceName": selectedDeviceConfig?.deviceName,
          "deviceCode": selectedDeviceConfig?.deviceCode,
          "unitCode": selectedUnitConfig?.unitCode,
        },
      );

      bool bSuccess = await widget.multi.addManager(newManager);
      if (bSuccess == false) {
        _showMessage("模拟失败");
      } else {
        _networkDevices = widget.multi.getManager(
          DeviceType.mock,
          CommStatus.connected,
        );
        _showMessage("模拟成功");
      }
    } catch (e) {
      _showMessage("模拟失败: $e");
    } finally {
      setState(() {
        _isConnecting = false;
      });
    }
  }

  Future<void> _stopConnect(ICommManager manager) async {
    try {
      await widget.multi.stopManager(manager);
      setState(() {
        _networkDevices = widget.multi.getManager(
          DeviceType.mock,
          CommStatus.connected,
        ); // 再取一次，刷新数据
      });

      _showMessage("断开连接成功");
    } catch (e) {
      _showMessage("断开连接失败: $e");
    }
  }

  Future<void> _startStopConnect(ICommManager manager) async {
    if (manager.status == CommStatus.connected) {
      await _stopConnect(manager);
    } else if (manager.status == CommStatus.stoped) {
      await _startConnect(manager);
    }
  }

  Future<void> _startConnect(ICommManager manager) async {
    try {
      await widget.multi.startManager(manager);
      setState(() {
        _networkDevices = widget.multi.getManager(
          DeviceType.mock,
          CommStatus.connected,
        ); // 再取一次，刷新数据
      });

      _showMessage("断开连接成功");
    } catch (e) {
      _showMessage("断开连接失败: $e");
    }
  }

  Future<void> _disconnect(ICommManager manager) async {
    try {
      await widget.multi.disconnectManager(manager);
      setState(() {
        _networkDevices = widget.multi.getManager(
          DeviceType.mock,
          CommStatus.connected,
        ); // 再取一次，刷新数据
      });

      _showMessage("断开连接成功");
    } catch (e) {
      _showMessage("断开连接失败: $e");
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _getDeviceDisplayName(ICommManager manager) {
    return manager.getDeviceName() ?? "NoName";
  }

  // 设备名称改变时更新单位选项
  void _onDeviceChanged(DeviceConfig? deviceConfig) {
    setState(() {
      selectedDeviceConfig = deviceConfig;
      selectedUnitConfig = null; // 重置单位选择
    });
  }

  void _showDisconnectDialog(ICommManager manager) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("确认断开连接"),
        content: Text("确定要断开与 ${_getDeviceDisplayName(manager)} 的连接吗？"),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("取消"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _disconnect(manager);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text("断开"),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}
