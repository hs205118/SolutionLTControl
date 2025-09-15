import 'package:flutter/material.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
import '../../../../data/repositories/settings_repository_impl.dart';
import 'package:provider/provider.dart';

// 模拟设备扫描组件
class ScanMockWidget extends StatefulWidget {
  final MultiCommManager multi;

  const ScanMockWidget({Key? key, required this.multi}) : super(key: key);

  @override
  State<ScanMockWidget> createState() => _ScanMockWidgetState();
}

class _ScanMockWidgetState extends State<ScanMockWidget> {
  DeviceConfig? selectedDeviceConfig;
  UnitConfig? selectedUnitConfig;

  bool _isConnecting = false;
  List<GenericCommManager> _networkDevices = [];

  @override
  void initState() {
    super.initState();
    _refreshNetworkDevices();
  }

  // 刷新网络设备列表
  Future<void> _refreshNetworkDevices() async {
    final managers = await widget.multi.getManager(DeviceType.mock);
    print("网络设备2222：" + _networkDevices.length.toString());
    setState(() {
      _networkDevices = managers
          .whereType<GenericCommManager>() // 更安全
          .toList();
      print("网络设备：" + _networkDevices.length.toString());
    });
  }

  Future<void> _connect() async {
    setState(() {
      _isConnecting = true;
    });

    try {
      final newManager = GenericCommManager(
        type: DeviceType.mock,
        config: {'interval': 1000},
      );

      bool bSuccess = await widget.multi.addManager(newManager);
      if (bSuccess == false) {
        _showMessage("模拟失败");
      } else {
        _showMessage("模拟成功");
        _refreshNetworkDevices();
      }
    } catch (e) {
      _showMessage("模拟失败: $e");
    } finally {
      setState(() {
        _isConnecting = false;
      });
    }
  }

  Future<void> _disconnect(GenericCommManager manager) async {
    try {
      //await widget.multi.removeManager(manager);
      _showMessage("断开连接成功");
      _refreshNetworkDevices();
    } catch (e) {
      _showMessage("断开连接失败: $e");
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _getDeviceDisplayName(GenericCommManager manager) {
    return "127.0.0.1:8888";
    //final config = manager._config;
    //final ip = config['ip'] ?? '未知IP';
    //final port = config['port'] ?? '未知端口';
    //return '$ip:$port';
  }

  @override
  Widget build(BuildContext context) {
    final settingsConfig = context.watch<SettingsRepositoryImpl>();

    return Scaffold(
      //appBar: AppBar(title: const Text("网络连接")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DropdownButtonFormField<DeviceConfig>(
              value: selectedDeviceConfig,
              hint: Text("选择设备类型"),
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                labelText: "设备类型",
              ),
              items:
                  settingsConfig?.currentConfig.deviceList.map((deviceConfig) {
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
                      child: Text(unitConfig.unitName),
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
                  "已连接的网络设备",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _refreshNetworkDevices,
                  tooltip: "刷新列表",
                ),
              ],
            ),
            const SizedBox(height: 12),

            Expanded(
              child: _networkDevices.isEmpty
                  ? const Center(
                      child: Text(
                        "暂无已连接的网络设备",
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
                            trailing: ElevatedButton(
                              onPressed: () => _showDisconnectDialog(device),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text("断开"),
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

  // 设备名称改变时更新单位选项
  void _onDeviceChanged(DeviceConfig? deviceConfig) {
    setState(() {
      selectedDeviceConfig = deviceConfig;
      selectedUnitConfig = null; // 重置单位选择
    });
  }

  void _showDisconnectDialog(GenericCommManager manager) {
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
