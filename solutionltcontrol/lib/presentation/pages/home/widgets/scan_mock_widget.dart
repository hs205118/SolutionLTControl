import 'package:flutter/material.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';

class ScanMockWidget extends StatefulWidget {
  final MultiCommManager multi;
  final SettingsConfig? settingsConfig;

  const ScanMockWidget({Key? key, required this.multi, this.settingsConfig})
    : super(key: key);

  @override
  State<ScanMockWidget> createState() => _ScanMockWidgetState();
}

class _ScanMockWidgetState extends State<ScanMockWidget> {
  int counter = 1;

  // 下拉选择的状态
  DeviceConfig? selectedDeviceConfig;
  UnitConfig? selectedUnitConfig;

  @override
  void initState() {
    super.initState();
    _loadConnectedDevices();
  }

  // 加载已连接的设备
  void _loadConnectedDevices() {
    // 这里应该从 widget.multi 中获取已连接的设备
    // 示例代码，实际需要根据 MultiCommManager 的接口调整
    setState(() {
      // connectedDevices = widget.multi.getConnectedDevices()
      //   .map((manager) => ConnectedDevice(
      //     manager: manager,
      //     displayName: "设备${manager.id ?? counter}",
      //   )).toList();
    });
  }

  // 添加新的模拟设备
  Future<void> _addNewMockDevice() async {
    if (selectedDeviceConfig == null || selectedUnitConfig == null) {
      _showMessage("请先选择设备和单位配置");
      return;
    }

    try {
      final newManager = GenericCommManager(
        type: DeviceType.mock,
        config: {
          'interval': 1000,
          'deviceCode': selectedDeviceConfig!.deviceCode,
          'deviceName': selectedDeviceConfig!.deviceName,
          'unitName': selectedUnitConfig!.unitName,
        },
      );

      await widget.multi.addManager(newManager);

      final newDevice = ConnectedDevice(
        manager: newManager,
        displayName:
            "${selectedDeviceConfig!.deviceName} - ${selectedUnitConfig!.unitName}",
      );

      setState(() {
        connectedDevices.add(newDevice);
        counter++;
      });

      _showMessage("已添加模拟设备: ${newDevice.displayName}");
    } catch (e) {
      _showMessage("添加设备失败: $e");
    }
  }

  // 断开设备连接
  Future<void> _disconnectDevice(int index) async {
    try {
      final device = connectedDevices[index];
      await widget.multi.removeManager(device.manager);

      setState(() {
        connectedDevices.removeAt(index);
      });

      _showMessage("已断开连接: ${device.displayName}");
    } catch (e) {
      _showMessage("断开连接失败: $e");
    }
  }

  // 设备名称改变时更新单位选项
  void _onDeviceChanged(DeviceConfig? deviceConfig) {
    setState(() {
      selectedDeviceConfig = deviceConfig;
      selectedUnitConfig = null; // 重置单位选择
    });
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("设备管理"),
        backgroundColor: Colors.blue.shade100,
      ),
      body: Column(
        children: [
          // 上半部分：已连接设备列表
          Expanded(
            flex: 2,
            child: Container(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "已连接设备 (${connectedDevices.length})",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 12),
                  Expanded(
                    child: connectedDevices.isEmpty
                        ? Center(
                            child: Text(
                              "暂无已连接设备",
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 16,
                              ),
                            ),
                          )
                        : ListView.builder(
                            itemCount: connectedDevices.length,
                            itemBuilder: (context, index) {
                              final device = connectedDevices[index];
                              return Card(
                                margin: EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: device.isConnected
                                        ? Colors.green
                                        : Colors.red,
                                    child: Icon(
                                      device.isConnected
                                          ? Icons.link
                                          : Icons.link_off,
                                      color: Colors.white,
                                    ),
                                  ),
                                  title: Text(device.displayName),
                                  subtitle: Text(
                                    device.isConnected ? "已连接" : "已断开",
                                    style: TextStyle(
                                      color: device.isConnected
                                          ? Colors.green
                                          : Colors.red,
                                    ),
                                  ),
                                  trailing: device.isConnected
                                      ? IconButton(
                                          icon: Icon(
                                            Icons.close,
                                            color: Colors.red,
                                          ),
                                          onPressed: () =>
                                              _disconnectDevice(index),
                                          tooltip: "断开连接",
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),

          Divider(thickness: 2),

          // 下半部分：添加模拟设备
          Expanded(
            flex: 1,
            child: Container(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "添加模拟设备",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 16),

                  // 设备选择下拉框
                  DropdownButtonFormField<DeviceConfig>(
                    value: selectedDeviceConfig,
                    hint: Text("选择设备类型"),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: "设备类型",
                    ),
                    items:
                        widget.settingsConfig?.deviceList.map((deviceConfig) {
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

                  SizedBox(height: 16),

                  // 添加设备按钮
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _addNewMockDevice,
                      icon: Icon(Icons.add),
                      label: Text("添加模拟设备"),
                      style: ElevatedButton.styleFrom(
                        padding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
