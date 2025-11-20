import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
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
    debugPrint('[_ScanMockWidgetState] buildScanningWidget called');

    try {
      final lang = context.watch<DownloadLanguageProvider>();
      final userConfigProvider = context.watch<UserConfigProvider>();

      final settingsConfig = Provider.of<DownloadConfigProvider>(
        context,
        listen: true,
      );
      debugPrint('[_ScanMockWidgetState] ConfigProvider obtained');

      if (settingsConfig.currentSettingsConfigData.deviceList.isEmpty) {
        debugPrint('[_ScanMockWidgetState] Device list is empty');
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.warning_amber, size: 48, color: Colors.orange),
                const SizedBox(height: 16),
                Text(
                  lang.translate('mock.no_device_config'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  lang.translate('mock.add_device_config_hint'),
                  style: const TextStyle(color: Colors.grey),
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
            Text(
              lang.translate('mock.title'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
              hint: Text(lang.translate('mock.select_device_type')),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: lang.translate('mock.device_type_label'),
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
              hint: Text(lang.translate('mock.select_unit_config')),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: lang.translate('mock.unit_config_label'),
              ),
              items: selectedDeviceConfig?.listUnit.map((unitConfig) {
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
                onPressed: _isConnecting
                    ? null
                    : () {
                        _connect(userConfigProvider);
                      },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _isConnecting
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(lang.translate('common.connecting_ellipsis')),
                        ],
                      )
                    : Text(
                        lang.translate('action.connect'),
                        style: const TextStyle(fontSize: 16),
                      ),
              ),
            ),
          ],
        ),
      );
    } catch (e, stackTrace) {
      debugPrint('[_ScanMockWidgetState] Error in buildScanningWidget: $e');
      debugPrint('[_ScanMockWidgetState] StackTrace: $stackTrace');
      final lang = context.watch<DownloadLanguageProvider>();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                lang.translate('scan.page_load_failed'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${lang.translate('common.error_info_prefix')}$e',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
  }

  Future<void> _connect(UserConfigProvider userConfigProvider) async {
    debugPrint('[_ScanMockWidgetState] _connect called');
    final lang = context.read<DownloadLanguageProvider>();
    if (selectedDeviceConfig == null) {
      showMessage(lang.translate('mock.please_select_device_type'));
      return;
    }

    if (selectedUnitConfig == null) {
      showMessage(lang.translate('mock.please_select_unit_config'));
      return;
    }

    //如果当前连接设备超过指定数量则不允许连接
    //如果-1则不限制数量
    var deviceQuantity = userConfigProvider.getDeviceQuantity();
    if (getConnectedDevicesQty() >= deviceQuantity) {
      showMessageBottom(
        '${lang.translate('ble.max_reached_prefix')} ($deviceQuantity) ${lang.translate('ble.max_reached_suffix')}',
      );
      return;
    }

    if (_isConnecting) {
      showMessage(lang.translate('common.connecting_ellipsis'));
      return;
    }

    setState(() {
      _isConnecting = true;
    });
    String strDeviceId;
    final deviceCode = selectedDeviceConfig?.deviceCode.toString();
    final unitCode = selectedUnitConfig?.unitCode.toString();
    if (deviceCode != null &&
        deviceCode.isNotEmpty &&
        unitCode != null &&
        unitCode.isNotEmpty) {
      strDeviceId = '${deviceCode}_$unitCode';
    } else {
      // 若只有一个存在则返回那个值，两个都不存在则返回空字符串
      strDeviceId = deviceCode ?? unitCode ?? '';
    }
    try {
      debugPrint('[_ScanMockWidgetState] Creating GenericCommManager...');
      final newManager = GenericCommManager(
        type: DeviceType.mock,
        deviceId: strDeviceId,
        config: {
          'interval': 1000,
          "deviceName": selectedDeviceConfig?.deviceName,
          "deviceCode": selectedDeviceConfig?.deviceCode,
          "unitCode": selectedUnitConfig?.unitCode,
          "userProvider": userConfigProvider,
        },
        showName: selectedDeviceConfig?.deviceName ?? 'Mock Device',
      );

      debugPrint('[_ScanMockWidgetState] Adding manager to multi...');
      bool success = await widget.multi.addManager(newManager);
      debugPrint('[_ScanMockWidgetState] addManager result: $success');

      if (success) {
        showMessage(lang.translate('mock.connect_success'));
        refreshConnectedDevices();
        // 清空选择
        setState(() {
          selectedDeviceConfig = null;
          selectedUnitConfig = null;
        });
      } else {
        showMessage(lang.translate('mock.connect_failed_maybe_exists'));
        // 显示详细错误对话框
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.warning, color: Colors.orange),
                  const SizedBox(width: 8),
                  Text(lang.translate('ble.connect_failed_title')),
                ],
              ),
              content: Text(
                '${lang.translate('mock.cannot_connect_reasons')}\n'
                '${lang.translate('mock.cannot_connect_reasons_details')}',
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
      }
    } catch (e, stackTrace) {
      debugPrint('[_ScanMockWidgetState] Error in _connect: $e');
      debugPrint('[_ScanMockWidgetState] StackTrace: $stackTrace');
      showMessage('${lang.translate('mock.connect_failed_prefix')}$e');

      // 显示详细错误对话框
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.red),
                const SizedBox(width: 8),
                Text(lang.translate('ble.connect_error_title')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lang.translate('ble.connect_error_prefix')),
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
                child: Text(lang.translate('common.ok')),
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

  void setConnected(ICommManager mgr) {}

  void _onDeviceChanged(DeviceConfig? deviceConfig) {
    setState(() {
      selectedDeviceConfig = deviceConfig;
      selectedUnitConfig = null;
    });
  }
}
