import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../services/communication/multi_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
import 'package:provider/provider.dart';
import 'scan_base_widget.dart';

// 模拟设备扫描组件
class ScanMockWidget extends ScanBaseWidget {
  const ScanMockWidget({super.key, required super.multi});

  @override
  State<ScanMockWidget> createState() => _ScanMockWidgetState();
}

class _ScanMockWidgetState extends ScanBaseWidgetState<ScanMockWidget> {
  @override
  DeviceType get deviceType => DeviceType.mock;

  DeviceConfig? selectedDeviceConfig;
  UnitConfig? selectedUnitConfig;
  bool _isConnecting = false;

  @override
  Widget buildScanningWidget(BuildContext context) {
    final settingsConfig = context.watch<ConfigProvider>();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "模拟设备连接",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),

          // 设备类型选择
          DropdownButtonFormField<DeviceConfig>(
            value:
                settingsConfig.currentSettingsConfigData.deviceList.contains(
                  selectedDeviceConfig,
                )
                ? selectedDeviceConfig
                : null,
            hint: const Text("选择设备类型"),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: "设备类型",
            ),
            items: settingsConfig.currentSettingsConfigData.deviceList.map((
              deviceConfig,
            ) {
              return DropdownMenuItem<DeviceConfig>(
                value: deviceConfig,
                child: Text(deviceConfig.deviceName),
              );
            }).toList(),
            onChanged: _onDeviceChanged,
          ),

          const SizedBox(height: 12),

          // 单位选择下拉框
          DropdownButtonFormField<UnitConfig>(
            value: selectedUnitConfig,
            hint: const Text("选择单位配置"),
            decoration: const InputDecoration(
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

          const Spacer(),

          // 连接按钮
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isConnecting ? null : _connect,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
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
                  : const Text("连接", style: TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _connect() async {
    if (selectedDeviceConfig == null) {
      showMessage("请选择设备类型");
      return;
    }

    if (selectedUnitConfig == null) {
      showMessage("请选择单位配置");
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

      bool success = await widget.multi.addManager(newManager);
      if (success) {
        showMessage("模拟连接成功");
        refreshConnectedDevices();
        // 清空选择
        setState(() {
          selectedDeviceConfig = null;
          selectedUnitConfig = null;
        });
      } else {
        showMessage("模拟连接失败");
      }
    } catch (e) {
      showMessage("模拟连接失败: $e");
    } finally {
      setState(() {
        _isConnecting = false;
      });
    }
  }

  void _onDeviceChanged(DeviceConfig? deviceConfig) {
    setState(() {
      selectedDeviceConfig = deviceConfig;
      selectedUnitConfig = null;
    });
  }
}
