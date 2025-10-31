import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../data/repositories/settings_config.dart';
import 'package:provider/provider.dart';
import '../../../config/app_config.dart';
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
    print('[_ScanMockWidgetState] buildScanningWidget called');

    try {
      final settingsConfig = Provider.of<ConfigProvider>(context, listen: true);
      print('[_ScanMockWidgetState] ConfigProvider obtained');

      if (settingsConfig.currentSettingsConfigData.deviceList.isEmpty) {
        print('[_ScanMockWidgetState] Device list is empty');
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.warning_amber, size: 48, color: Colors.orange),
                SizedBox(height: 16),
                Text(
                  '暂无设备配置',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(
                  '请先在设置中添加设备配置',
                  style: TextStyle(color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      }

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
    } catch (e, stackTrace) {
      print('[_ScanMockWidgetState] Error in buildScanningWidget: $e');
      print('[_ScanMockWidgetState] StackTrace: $stackTrace');

      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                '页面加载失败',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                '错误信息: $e',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
  }

  Future<void> _connect() async {
    print('[_ScanMockWidgetState] _connect called');

    if (selectedDeviceConfig == null) {
      showMessage("请选择设备类型");
      return;
    }

    if (selectedUnitConfig == null) {
      showMessage("请选择单位配置");
      return;
    }

    //如果当前连接设备超过指定数量则不允许连接
    //如果-1则不限制数量
    var deviceQuantity = AppConfig.instance.deviceQuantity;
    if (deviceQuantity > 0 && connectedDevices.length >= deviceQuantity) {
      showMessageBottom("已达到最大连接设备数量 ($deviceQuantity)，无法连接更多设备");
      return;
    }

    if (_isConnecting) {
      showMessage("连接进行中，请稍候...");
      return;
    }

    setState(() {
      _isConnecting = true;
    });
    String strDeviceId;
    final deviceCode = selectedDeviceConfig?.deviceCode?.toString();
    final unitCode = selectedUnitConfig?.unitCode?.toString();
    if (deviceCode != null &&
        deviceCode.isNotEmpty &&
        unitCode != null &&
        unitCode.isNotEmpty) {
      strDeviceId = '${deviceCode}_${unitCode}';
    } else {
      // 若只有一个存在则返回那个值，两个都不存在则返回空字符串
      strDeviceId = deviceCode ?? unitCode ?? '';
    }
    try {
      print('[_ScanMockWidgetState] Creating GenericCommManager...');
      final newManager = GenericCommManager(
        type: DeviceType.mock,
        deviceId: strDeviceId,
        config: {
          'interval': 1000,
          "deviceName": selectedDeviceConfig?.deviceName,
          "deviceCode": selectedDeviceConfig?.deviceCode,
          "unitCode": selectedUnitConfig?.unitCode,
        },
      );

      print('[_ScanMockWidgetState] Adding manager to multi...');
      bool success = await widget.multi.addManager(newManager);
      print('[_ScanMockWidgetState] addManager result: $success');

      if (success) {
        showMessage("模拟连接成功");
        refreshConnectedDevices();
        // 清空选择
        setState(() {
          selectedDeviceConfig = null;
          selectedUnitConfig = null;
        });
      } else {
        showMessage("模拟连接失败：设备可能已存在或无法添加");

        // 显示详细错误对话框
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.warning, color: Colors.orange),
                  SizedBox(width: 8),
                  Text("连接失败"),
                ],
              ),
              content: const Text(
                "无法添加模拟设备。可能的原因：\n"
                "• 该设备配置已经存在\n"
                "• 设备管理器未正确初始化\n"
                "• 配置参数不正确",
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
    } catch (e, stackTrace) {
      print('[_ScanMockWidgetState] Error in _connect: $e');
      print('[_ScanMockWidgetState] StackTrace: $stackTrace');
      showMessage("模拟连接失败: $e");

      // 显示详细错误对话框
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.error_outline, color: Colors.red),
                SizedBox(width: 8),
                Text("连接错误"),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("连接过程中发生错误："),
                const SizedBox(height: 8),
                Text(
                  '$e',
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
    } finally {
      if (mounted) {
        setState(() {
          _isConnecting = false;
        });
      }
    }
  }

  @override
  void setConnected(ICommManager mgr) {}

  void _onDeviceChanged(DeviceConfig? deviceConfig) {
    setState(() {
      selectedDeviceConfig = deviceConfig;
      selectedUnitConfig = null;
    });
  }
}
