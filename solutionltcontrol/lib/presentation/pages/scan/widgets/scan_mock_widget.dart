import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
import 'package:provider/provider.dart';

// 模拟设备扫描组件
class ScanMockWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanMockWidget({super.key, required this.multi});

  @override
  State<ScanMockWidget> createState() => _ScanMockWidgetState();
}

class _ScanMockWidgetState extends State<ScanMockWidget> {
  DeviceConfig? selectedDeviceConfig;
  UnitConfig? selectedUnitConfig;

  bool _isConnecting = false;
  late List<ICommManager> _networkDevices;

  @override
  void initState() {
    super.initState();
    // 初始化时取一次
    _networkDevices = widget.multi.getManager(
      DeviceType.mock,
      CommStatus.connected,
    );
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
            DropdownButtonFormField<DeviceConfig>(
              value:
                  settingsConfig.currentSettingsConfigData.deviceList.contains(
                    selectedDeviceConfig,
                  )
                  ? selectedDeviceConfig
                  : null,
              hint: Text("选择设备类型"),
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                labelText: "设备类型",
              ),
              items:
                  settingsConfig.currentSettingsConfigData.deviceList.map((
                    deviceConfig,
                  ) {
                    return DropdownMenuItem<DeviceConfig>(
                      value: deviceConfig,
                      child: Text(deviceConfig.deviceName),
                    );
                  }).toList() ??
                  [],
              onChanged: _onDeviceChanged,
            ),

            SizedBox(height: 12),

            // 单位选择下拉框
            DropdownButtonFormField<UnitConfig>(
              value: selectedUnitConfig,
              hint: Text("选择单位配置"),
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                labelText: "单位配置",
              ),
              items:
                  selectedDeviceConfig?.listUnit.map((unitConfig) {
                    return DropdownMenuItem<UnitConfig>(
                      value: unitConfig,
                      child: Text(unitConfig.material),
                    );
                  }).toList() ??
                  [],
              onChanged: (UnitConfig? unitConfig) {
                setState(() {
                  selectedUnitConfig = unitConfig;
                });
              },
            ),
            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isConnecting ? null : _connect,
                child: _isConnecting
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text("连接中..."),
                        ],
                      )
                    : const Text("连接"),
              ),
            ),

            const SizedBox(height: 24),
            const Divider(),

            // 已连接设备列表
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "已连接的设备",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                //IconButton(
                //  icon: const Icon(Icons.refresh),
                //  onPressed: _refreshNetworkDevices,
                //  tooltip: "刷新列表",
                //),
              ],
            ),
            const SizedBox(height: 12),

            Expanded(
              child: _networkDevices.isEmpty
                  ? const Center(
                      child: Text(
                        "暂无已连接的设备",
                        style: TextStyle(color: Colors.grey, fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _networkDevices.length,
                      itemBuilder: (context, index) {
                        final device = _networkDevices[index];
                        return Card(
                          child: ListTile(
                            leading: const Icon(
                              Icons.router,
                              color: Colors.green,
                            ),
                            title: Text(_getDeviceDisplayName(device)),
                            subtitle: Text(
                              "状态: ", //${device.isConnected ? '已连接' : '未连接'}",
                              style: TextStyle(
                                color: Colors.green,
                                //color: device.isConnected
                                //    ? Colors.green
                                //    : Colors.red,
                              ),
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
                                ElevatedButton(
                                  onPressed: () =>
                                      _showDisconnectDialog(device),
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
                    ),
            ),
          ],
        ),
      ),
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
