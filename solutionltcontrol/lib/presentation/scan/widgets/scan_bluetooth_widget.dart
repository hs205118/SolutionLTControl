// 蓝牙设备扫描组件
// ignore_for_file: use_build_context_synchronously, deprecated_member_use

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/help/permission_purpose_dialog.dart';

import '../../../../data/datasources/communication/i_comm_manager.dart';
import '../../../../data/models/device_type.dart';
import '../../../../services/communication/generic_comm_manager.dart';
import '../../../../core/utils/log.dart';
import 'ble_device_filter.dart';
import 'scan_base_widget.dart';

class ScanBluetoothWidget extends ScanBaseWidget {
  const ScanBluetoothWidget({
    super.key,
    required super.multi,
    super.showConnectedDevices,
    super.managerUsage,
    this.onConnected,
  });

  final ValueChanged<ICommManager>? onConnected;

  @override
  State<ScanBluetoothWidget> createState() => _ScanBluetoothWidgetState();
}

class _ScanBluetoothWidgetState
    extends ScanBaseWidgetState<ScanBluetoothWidget> {
  @override
  DeviceType get deviceType => DeviceType.bluetoothClient;

  List<BluetoothDevice> devices = [];
  List<ScanResult> scanResults = [];
  Map<String, BluetoothConnectionState> deviceStates = {};
  bool isScanning = false;
  bool bluetoothEnabled = false;
  StreamSubscription<List<ScanResult>>? scanSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;
  List<StreamSubscription<BluetoothConnectionState>>? connectionSubscriptions =
      [];

  // BLE 设备过滤器配置
  final BleDeviceFilter deviceFilter = const BleDeviceFilter();

  @override
  void initState() {
    super.initState();
    initBluetooth();
  }

  @override
  void dispose() {
    scanSubscription?.cancel();
    _adapterStateSubscription?.cancel();
    for (var subscription in connectionSubscriptions ?? []) {
      subscription.cancel();
    }
    super.dispose();
  }

  Future<void> initBluetooth() async {
    // 检测鸿蒙平台: Platform.operatingSystem == 'ohos'
    final isOHOS = Platform.operatingSystem.toLowerCase() == 'ohos';

    try {
      // Windows 平台不支持蓝牙
      if (Platform.isWindows) {
        debugPrint("initBluetooth windows 未运行");
        return;
      }

      // 检查蓝牙权限状态（Android 和 OHOS），不主动请求
      // 权限将在用户点击扫描按钮时通过 requestPermissions() 请求
      if (Platform.isAndroid || isOHOS) {
        final btScan = await Permission.bluetoothScan.status;
        final btConnect = await Permission.bluetoothConnect.status;
        final location = await Permission.location.status;
        if (!btScan.isGranted || !btConnect.isGranted || !location.isGranted) {
          // 权限未授予，将在用户点击扫描时请求
          debugPrint(
              '[ScanBluetooth] Permissions not yet granted, will request when user taps Scan');
          return;
        }
      }

      await checkBluetoothState();

      _adapterStateSubscription ??=
          FlutterBluePlus.adapterState.listen((state) {
        if (mounted) {
          setState(() {
            bluetoothEnabled = state == BluetoothAdapterState.on;
          });
          if (!bluetoothEnabled) {
            stopScan();
            final lang = context.read<DownloadLanguageProvider>();
            showMessage(lang.translate('ble.turned_off'));
          }
        }
      });

      await getConnectedDevices();
    } on PlatformException catch (e) {
      // 处理平台特定异常（如鸿蒙模拟器缺少蓝牙权限）
      debugPrint(
          '[_ScanBluetoothWidgetState] PlatformException in initBluetooth: $e');
      if (mounted) {
        final lang = context.read<DownloadLanguageProvider>();
        String message =
            '${lang.translate('ble.init_failed_prefix')}${e.message}';
        if (isOHOS && e.message?.contains('BLUETOOTH') == true) {
          message = lang.translate('ble.ohos_simulator_not_supported');
        }
        showMessage(message);
      }
    } catch (e) {
      debugPrint('[_ScanBluetoothWidgetState] Error in initBluetooth: $e');
      final lang = context.read<DownloadLanguageProvider>();
      showMessage('${lang.translate('ble.init_failed_prefix')}$e');
    }
  }

  Future<void> requestPermissions() async {
    final isOHOS = Platform.operatingSystem.toLowerCase() == 'ohos';

    if (Platform.isAndroid || isOHOS) {
      List<Permission> permissions = [];

      if (await Permission.bluetoothScan.isDenied) {
        permissions.add(Permission.bluetoothScan);
      }
      if (await Permission.bluetoothConnect.isDenied) {
        permissions.add(Permission.bluetoothConnect);
      }
      if (await Permission.bluetoothAdvertise.isDenied) {
        permissions.add(Permission.bluetoothAdvertise);
      }
      if (await Permission.location.isDenied) {
        permissions.add(Permission.location);
      }

      if (permissions.isNotEmpty) {
        // 在请求权限前，先向用户说明权限用途
        if (mounted) {
          final purposes = <PermissionPurpose>[
            if (permissions.contains(Permission.bluetoothScan) ||
                permissions.contains(Permission.bluetoothConnect) ||
                permissions.contains(Permission.bluetoothAdvertise))
              const PermissionPurpose(
                icon: Icons.bluetooth,
                titleKey: 'permission.purpose.bluetooth.title',
                descriptionKey: 'permission.purpose.bluetooth.desc',
              ),
            if (permissions.contains(Permission.location))
              const PermissionPurpose(
                icon: Icons.location_on,
                titleKey: 'permission.purpose.location_ble.title',
                descriptionKey: 'permission.purpose.location_ble.desc',
              ),
          ];

          if (purposes.isNotEmpty) {
            final userAccepted =
                await showPermissionPurposeDialog(context, purposes);
            if (!userAccepted) {
              debugPrint(
                  '[ScanBluetooth] User dismissed permission purpose dialog');
              return;
            }
          }
        }

        debugPrint(
            '[ScanBluetooth] Requesting permissions on ${Platform.operatingSystem}: $permissions');
        Map<Permission, PermissionStatus> results = await permissions.request();

        bool hasRequiredPermissions = true;
        results.forEach((permission, status) {
          debugPrint('[ScanBluetooth] Permission $permission: $status');
          if (status != PermissionStatus.granted &&
              status != PermissionStatus.limited) {
            hasRequiredPermissions = false;
          }
        });

        if (!hasRequiredPermissions) {
          if (mounted) {
            final lang = context.read<DownloadLanguageProvider>();
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(lang.translate('ble.perm_title')),
                content: Text(lang.translate('ble.perm_content')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(lang.translate('common.cancel')),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      openAppSettings();
                    },
                    child: Text(lang.translate('ble.go_settings')),
                  ),
                ],
              ),
            );
          }
        }
      } else {
        debugPrint('[ScanBluetooth] All permissions already granted');
      }
    }
  }

  Future<void> checkBluetoothState() async {
    try {
      BluetoothAdapterState state = await FlutterBluePlus.adapterState.first;
      if (mounted) {
        setState(() {
          bluetoothEnabled = state == BluetoothAdapterState.on;
        });
      }
    } catch (e) {
      debugPrint(
        '[_ScanBluetoothWidgetState] Error checking bluetooth state: $e',
      );
    }
  }

  Future<void> getConnectedDevices() async {
    try {
      List<BluetoothDevice> connectedDevices = FlutterBluePlus.connectedDevices;

      for (BluetoothDevice device in connectedDevices) {
        // 注意：已连接的设备无法获取广播数据来验证 SolutionLT 标记
        // 这里我们添加已连接的设备，但在实际应用中，
        // 应该通过服务特征或其他方式验证设备身份
        if (!devices.any((d) => d.remoteId == device.remoteId)) {
          devices.add(device);
          deviceStates[device.remoteId.toString()] =
              BluetoothConnectionState.connected;

          var subscription = device.connectionState.listen((state) {
            if (mounted) {
              setState(() {
                deviceStates[device.remoteId.toString()] = state;
              });
            }
          });
          connectionSubscriptions?.add(subscription);
        }
      }
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint(
        '[_ScanBluetoothWidgetState] Error getting connected devices: $e',
      );
    }
  }

  Future<void> startScan() async {
    await requestPermissions();

    // 如果权限刚授予但蓝牙状态未初始化，重新初始化
    if (!bluetoothEnabled) {
      await checkBluetoothState();
      // 设置蓝牙状态监听（仅在尚未监听时）
      _adapterStateSubscription ??=
          FlutterBluePlus.adapterState.listen((state) {
        if (mounted) {
          setState(() {
            bluetoothEnabled = state == BluetoothAdapterState.on;
          });
          if (!bluetoothEnabled) {
            stopScan();
            final lang = context.read<DownloadLanguageProvider>();
            showMessage(lang.translate('ble.turned_off'));
          }
        }
      });
    }

    final lang = context.read<DownloadLanguageProvider>();
    if (!bluetoothEnabled) {
      showMessage(lang.translate('ble.please_enable'));
      return;
    }

    if (isScanning) {
      showMessage(lang.translate('ble.scanning_ellipsis'));
      return;
    }

    setState(() {
      isScanning = true;
      scanResults.clear();
      devices.clear();
    });

    try {
      bool isCurrentlyScanning = await FlutterBluePlus.isScanning.first;
      if (isCurrentlyScanning) {
        await FlutterBluePlus.stopScan();
      }

      Log.i('═══════════════════════════════════════════════');
      Log.i('[ScanBluetooth] 平台: ${Platform.operatingSystem}');
      Log.i('[ScanBluetooth] 开始扫描，无 serviceUuid/namePrefix 限制');
      Log.i('═══════════════════════════════════════════════');

      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
        androidUsesFineLocation: Platform.isAndroid,
        // 注意：iOS 上不传 withServices，否则只返回广播了指定 UUID 的设备
      );
      Log.i('[ScanBluetooth] startScan 调用完成');
      showMessage(lang.translate('ble.start_scanning'));

      scanSubscription = FlutterBluePlus.scanResults.listen(
        (results) {
          if (!mounted) return;

          // ─── 详细打印每个扫描结果 ───
          Log.i('┌─────────────────────────────────────────────');
          Log.i('│ [ScanBluetooth] 累计发现 ${results.length} 个设备');
          for (var r in results) {
            final ad = r.advertisementData;

            // manufacturerData: Map<int, List<int>>
            final mfgStr = ad.manufacturerData.isEmpty
                ? '(无)'
                : ad.manufacturerData.entries.map((e) {
                    final companyId =
                        '0x${e.key.toRadixString(16).padLeft(4, '0').toUpperCase()}';
                    final bytes = e.value
                        .map((b) => '0x${b.toRadixString(16).padLeft(2, '0')}')
                        .join(' ');
                    final ascii = String.fromCharCodes(
                        e.value.where((b) => b >= 0x20 && b < 0x7F));
                    return '$companyId [$bytes] ascii="$ascii"';
                  }).join('; ');

            // serviceData: Map<Guid, List<int>>
            final svcDataStr = ad.serviceData.isEmpty
                ? '(无)'
                : ad.serviceData.entries.map((e) {
                    final bytes = e.value
                        .map((b) => '0x${b.toRadixString(16).padLeft(2, '0')}')
                        .join(' ');
                    return '${e.key}: [$bytes]';
                  }).join('; ');

            //Log.i('│ ──────────────────────────────────────────');
            //Log.i('│ 设备名    : "${r.device.platformName}"');
            //Log.i('│ remoteId  : ${r.device.remoteId}');
            //Log.i('│ RSSI      : ${r.rssi} dBm');
            //Log.i('│ advName   : "${ad.advName}"');
            //Log.i('│ connectable: ${ad.connectable}');
            //Log.i('│ txPower   : ${ad.txPowerLevel ?? "(无)"}');
            //Log.i(
            //    '│ serviceUUIDs(${ad.serviceUuids.length}): ${ad.serviceUuids.isEmpty ? "(无)" : ad.serviceUuids.join(", ")}');
            //Log.i('│ serviceData: $svcDataStr');
            //Log.i('│ mfgData   : $mfgStr');
          }
          //Log.i('└─────────────────────────────────────────────');

          // ─── 过滤 ───
          final enableFilter =
              context.read<UserConfigProvider>().getEnableBleFilter();
          setState(() {
            scanResults = results.where((result) {
              if (!enableFilter) return true; // 用户关闭过滤 → 显示全部
              final pass = deviceFilter.matches(result);
              if (!pass) {
                Log.i(
                    '[ScanBluetooth] 过滤掉: "${result.device.platformName}" (${result.device.remoteId})');
              }
              return pass;
            }).toList();
            Log.i(
                '[ScanBluetooth] 过滤后显示 ${scanResults.length} 个 (enableFilter=$enableFilter)');
            updateDeviceList();
          });
        },
        onError: (error) {
          Log.e('[ScanBluetooth] 扫描错误', error: error);
          if (mounted) {
            showMessage('${lang.translate('ble.scan_error_prefix')}$error');
          }
        },
      );

      Timer(const Duration(seconds: 15), () {
        if (mounted) {
          Log.i('[ScanBluetooth] 扫描超时，共发现 ${devices.length} 个设备');
          stopScan();
        }
      });
    } catch (e) {
      Log.e('[ScanBluetooth] 扫描异常', error: e);
      if (mounted) {
        showMessage('${lang.translate('ble.scan_failed_prefix')}$e');
        setState(() {
          isScanning = false;
        });
      }
    }
  }

  void setConnected(ICommManager mgr) {
    debugPrint("设置设备连接成功");
    /*
    final idx = devices.indexWhere(
      (d) => d.remoteId.toString() == mgr.getDeviceId(),
    );
    final BluetoothD
    evice? device = idx != -1 ? devices[idx] : null;

    if (device != null && mounted) {
      setState(() {
        deviceStates[device.remoteId.toString()] =
            BluetoothConnectionState.connected;
      });
    }
    */
  }

  void updateDeviceList() {
    final connectedRemoteIds = widget.multi
        .getManagerNotDisconnect()
        .map((manager) => manager.getDeviceId())
        .toSet();
    for (ScanResult result in scanResults) {
      final remoteId = result.device.remoteId.toString();
      if (connectedRemoteIds.contains(remoteId)) {
        devices.removeWhere((d) => d.remoteId == result.device.remoteId);
        deviceStates.remove(remoteId);
        continue;
      }
      if (!devices.any((d) => d.remoteId == result.device.remoteId)) {
        devices.add(result.device);
        deviceStates[remoteId] = BluetoothConnectionState.disconnected;

        var subscription = result.device.connectionState.listen((state) {
          if (mounted) {
            setState(() {
              deviceStates[remoteId] = state;
            });
          }
        });
        connectionSubscriptions?.add(subscription);
      }
    }
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
      scanSubscription?.cancel();
      if (mounted) {
        setState(() {
          isScanning = false;
        });
        if (devices.isNotEmpty) {
          final lang = context.read<DownloadLanguageProvider>();
          showMessage(
            '${lang.translate('ble.scan_complete')}, ${lang.translate('ble.found')} ${devices.length} ${lang.translate('ble.devices')}',
          );
        } else {
          final lang = context.read<DownloadLanguageProvider>();
          showMessage(
            '${lang.translate('ble.scan_complete')}, ${lang.translate('ble.no_matching_devices')}',
          );
        }
      }
    } catch (e) {
      debugPrint('[_ScanBluetoothWidgetState] Error stopping scan: $e');
    }
  }

  String getConnectionStateText(BluetoothConnectionState state) {
    final lang = context.read<DownloadLanguageProvider>();
    switch (state) {
      case BluetoothConnectionState.connected:
        return lang.translate('ble.state.connected');
      case BluetoothConnectionState.connecting:
        return lang.translate('ble.state.connecting');
      case BluetoothConnectionState.disconnecting:
        return lang.translate('ble.state.disconnecting');
      case BluetoothConnectionState.disconnected:
        return lang.translate('ble.state.disconnected');
    }
  }

  Color getConnectionStateColor(BluetoothConnectionState state) {
    switch (state) {
      case BluetoothConnectionState.connected:
        return Colors.green;
      case BluetoothConnectionState.connecting:
      case BluetoothConnectionState.disconnecting:
        return Colors.orange;
      case BluetoothConnectionState.disconnected:
        return Colors.grey;
    }
  }

  @override
  Widget buildScanningWidget(BuildContext context) {
    // 检查是否有全局操作正在进行（来自父类）
    final hasGlobalOperation = super.hasActiveOperation;
    final lang = context.watch<DownloadLanguageProvider>();
    final userConfigProvider = context.watch<UserConfigProvider>();
    final enableBleFilter = userConfigProvider.getEnableBleFilter();

    // 根据过滤设置筛选设备列表
    // 名称判断：platformName 或对应 scanResult 的 advName 有一个非空即可
    final connectedRemoteIds = widget.multi
        .getManagerNotDisconnect()
        .map((manager) => manager.getDeviceId())
        .toSet();
    final visibleByConnectionMode = widget.showConnectedDevices
        ? devices
        : devices
            .where((d) => !connectedRemoteIds.contains(d.remoteId.toString()))
            .toList();
    final displayDevices = enableBleFilter
        ? visibleByConnectionMode.where((d) {
            if (d.platformName.isNotEmpty) return true;
            final sr = scanResults
                .where((r) => r.device.remoteId == d.remoteId)
                .firstOrNull;
            return sr != null && sr.advertisementData.advName.isNotEmpty;
          }).toList()
        : visibleByConnectionMode;

    return Column(
      children: [
        // 蓝牙状态栏
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          color: bluetoothEnabled
              ? Colors.green.withValues(alpha: 0.1)
              : Colors.red.withValues(alpha: 0.1),
          child: Row(
            children: [
              Icon(
                bluetoothEnabled ? Icons.bluetooth : Icons.bluetooth_disabled,
                color: bluetoothEnabled ? Colors.green : Colors.red,
              ),
              const SizedBox(width: 8),
              Text(
                bluetoothEnabled
                    ? lang.translate('ble.on')
                    : lang.translate('ble.off'),
                style: TextStyle(
                  color: bluetoothEnabled ? Colors.green : Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 16),
              // 过滤开关按钮
              FilterChip(
                label: Text(lang.translate('ble.filter')),
                selected: enableBleFilter,
                onSelected: (bool selected) {
                  userConfigProvider.setEnableBleFilter(selected);
                },
                selectedColor: Colors.blue.withValues(alpha: 0.2),
                checkmarkColor: Colors.blue,
                avatar: Icon(
                  enableBleFilter ? Icons.filter_alt : Icons.filter_alt_off,
                  size: 18,
                  color: enableBleFilter ? Colors.blue : Colors.grey,
                ),
              ),
              const Spacer(),
              ElevatedButton(
                // 如果有全局操作正在进行，禁用扫描按钮
                onPressed: hasGlobalOperation
                    ? null
                    : (isScanning ? stopScan : startScan),
                child: isScanning
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(lang.translate('ble.scanning')),
                        ],
                      )
                    : Text(lang.translate('ble.start_scan')),
              ),
            ],
          ),
        ),

        // 设备列表
        Expanded(
          child: displayDevices.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.bluetooth_searching,
                        size: 64,
                        color: Colors.grey,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        lang.translate('ble.no_devices_found'),
                        style: const TextStyle(
                          fontSize: 18,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isScanning
                            ? lang.translate('ble.scanning_ellipsis')
                            : lang.translate('ble.tap_to_scan'),
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: displayDevices.length,
                  itemBuilder: (context, index) {
                    return buildDeviceCard(displayDevices[index]);
                  },
                ),
        ),
      ],
    );
  }

  Widget buildDeviceCard(BluetoothDevice device) {
    final lang = context.read<DownloadLanguageProvider>();
    String deviceId = device.remoteId.toString();
    BluetoothConnectionState connectionState =
        deviceStates[deviceId] ?? BluetoothConnectionState.disconnected;

    ScanResult? scanResult = scanResults
            .where((result) => result.device.remoteId == device.remoteId)
            .isNotEmpty
        ? scanResults.firstWhere(
            (result) => result.device.remoteId == device.remoteId,
          )
        : null;

    // 使用父类的全局锁检查，确保只有一个设备可以操作
    final isThisDeviceConnecting = super.isOperationOwnedBy(deviceId);
    final hasOtherOperation =
        super.hasActiveOperation && !isThisDeviceConnecting;
    final canConnect =
        connectionState == BluetoothConnectionState.disconnected &&
            !super.hasActiveOperation;
    final userConfigProvider = context.watch<UserConfigProvider>();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Icon(
          Icons.bluetooth,
          color: getConnectionStateColor(connectionState),
          size: 28,
        ),
        title: Text(
          // platformName：iOS 从系统缓存读取（曾经连接过的设备名）
          // advName：当前广播包里的名字（iOS 不保证每次都有）
          // 优先显示 platformName，回退到 advName，都没有则显示"未知设备"
          () {
            if (device.platformName.isNotEmpty) return device.platformName;
            final sr = scanResults
                .where((r) => r.device.remoteId == device.remoteId)
                .firstOrNull;
            if (sr != null && sr.advertisementData.advName.isNotEmpty) {
              return sr.advertisementData.advName;
            }
            return lang.translate('common.unknown_device');
          }(),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 如果 advName 和 platformName 不同，额外显示广播名方便调试
            if (scanResults
                        .where((r) => r.device.remoteId == device.remoteId)
                        .firstOrNull
                        ?.advertisementData
                        .advName
                        .isNotEmpty ==
                    true &&
                scanResults
                        .where((r) => r.device.remoteId == device.remoteId)
                        .firstOrNull
                        ?.advertisementData
                        .advName !=
                    device.platformName)
              Text(
                '${lang.translate('ble.adv_name')}: ${scanResults.firstWhere((r) => r.device.remoteId == device.remoteId).advertisementData.advName}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            Text('${lang.translate('ble.mac')}: ${device.remoteId}'),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: getConnectionStateColor(
                      connectionState,
                    ).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: getConnectionStateColor(connectionState),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    getConnectionStateText(connectionState),
                    style: TextStyle(
                      color: getConnectionStateColor(connectionState),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (scanResult != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${lang.translate('ble.rssi')}: ${scanResult.rssi} dBm',
                      style: const TextStyle(color: Colors.blue, fontSize: 10),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        trailing: isThisDeviceConnecting
            ? SizedBox(
                width: 80,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: () => _cancelConnection(deviceId),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(40, 32),
                      ),
                      child: Text(
                        lang.translate('common.cancel'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              )
            : canConnect
                ? ElevatedButton(
                    onPressed: () =>
                        _connectToDevice(device, userConfigProvider),
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                    child: Text(
                      lang.translate('action.connect'),
                      style: const TextStyle(color: Colors.white),
                    ),
                  )
                : hasOtherOperation
                    ? Text(
                        lang.translate('common.waiting'),
                        style:
                            const TextStyle(color: Colors.grey, fontSize: 12),
                      )
                    : null,
      ),
    );
  }

  void _cancelConnection(String deviceId) {
    // 使用父类的 releaseOperationLock 释放锁
    super.releaseOperationLock(deviceId);
    final lang = context.read<DownloadLanguageProvider>();
    showMessage(lang.translate('ble.cancel_connect_ok'));
  }

  Future<void> _connectToDevice(
    BluetoothDevice device,
    UserConfigProvider userConfigProvider,
  ) async {
    String deviceId = device.remoteId.toString();
    final lang = context.read<DownloadLanguageProvider>();
    // 检查设备数量限制
    var deviceQuantity = userConfigProvider.getDeviceQuantity();
    if (getConnectedDevicesQty() >= deviceQuantity) {
      showMessageBottom(
        '${lang.translate('ble.max_reached_prefix')} ($deviceQuantity) ${lang.translate('ble.max_reached_suffix')}',
      );
      return;
    }

    String deviceName = device.platformName.isNotEmpty
        ? device.platformName
        : lang.translate('common.unknown_device');

    // 使用父类的全局锁机制，确保同一时间只有一个连接操作
    if (!acquireOperationLock(
      '${lang.translate('op.connecting_with_name')} $deviceName',
      token: deviceId,
      timeout: const Duration(seconds: 30),
    )) {
      return;
    }

    try {
      final newManager = GenericCommManager(
          type: DeviceType.bluetoothClient,
          deviceId: deviceId,
          config: {'deviceId': device.remoteId.toString()},
          showName: deviceName,
          usage: widget.managerUsage);

      //只运行，只有运行成功才添加这个对象
      bool success = await widget.multi.addManager(newManager);

      if (success) {
        debugPrint("连接成功");
        widget.onConnected?.call(newManager);
        // 连接成功后立即刷新已连接设备列表
        if (mounted) {
          refreshConnectedDevices();
        }
      } else {
        showMessage(lang.translate('ble.connect_failed_maybe_exists'));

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
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lang.translate('ble.cannot_connect_reasons')),
                  const SizedBox(height: 8),
                  Text(lang.translate('ble.cannot_connect_reasons_details')),
                  const SizedBox(height: 12),
                  Text(
                    '${lang.translate('common.device')}: $deviceName\n${lang.translate('ble.mac')}: ${device.remoteId}',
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
      }
    } catch (e, stackTrace) {
      debugPrint('[_ScanBluetoothWidgetState] Error connecting to device: $e');
      debugPrint('[_ScanBluetoothWidgetState] StackTrace: $stackTrace');
      showMessage('${lang.translate('ble.connect_failed_prefix')}$e');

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
      // 确保锁被释放（无论操作是否完成）
      if (mounted) {
        releaseOperationLock(deviceId);
      }
    }
  }
}
