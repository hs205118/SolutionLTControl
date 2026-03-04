// 蓝牙设备过滤配置
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// SolutionLT 设备标识配置
///
/// 硬件端实现说明：
/// 在你的嵌入式设备（如 ESP32、nRF52 等）中，需要在 BLE 广播数据中
/// 添加制造商特定数据 (Manufacturer Specific Data)，格式如下：
///
/// | 字段           | 长度    | 值                           |
/// |----------------|---------|------------------------------|
/// | Company ID     | 2 bytes | 0xFFFF (测试) 或你申请的 ID  |
/// | Magic Bytes    | 4 bytes | 0x53, 0x4C, 0x54, 0x43 ("SLTC") |
/// | Device Type    | 1 byte  | 设备类型标识                 |
/// | Protocol Ver   | 1 byte  | 协议版本                     |
///
/// ESP32 示例代码:
/// ```c
/// // 制造商数据
/// static uint8_t manufacturer_data[] = {
///     0xFF, 0xFF,       // Company ID (测试用)
///     'S', 'L', 'T', 'C', // Magic bytes: "SLTC"
///     0x01,             // Device type
///     0x01              // Protocol version
/// };
///
/// // 设置广播数据
/// esp_ble_gap_config_adv_data_raw(manufacturer_data, sizeof(manufacturer_data));
/// ```
class SolutionLTDeviceIdentifier {
  /// 制造商公司 ID (Bluetooth SIG Company Identifier)
  /// 0xFFFF 是保留给测试用的，正式产品需要向蓝牙 SIG 申请
  /// 申请地址: https://www.bluetooth.com/specifications/assigned-numbers/company-identifiers/
  static const int companyId = 0xFFFF;

  /// 设备识别魔数 "SLTC" (SolutionLT Control)
  /// 这是你的专属标记，所有出厂设备都应该包含这个标记
  static const List<int> magicBytes = [0x53, 0x4C, 0x54, 0x43]; // "SLTC"

  /// 设备类型定义
  static const int deviceTypeGeneric = 0x01;
  static const int deviceTypeSensor = 0x02;
  static const int deviceTypeController = 0x03;
  static const int deviceTypeGateway = 0x04;

  /// 当前协议版本
  static const int protocolVersion = 0x01;

  /// 验证制造商数据是否包含 SolutionLT 标记
  static bool validateManufacturerData(List<int> data) {
    // 数据长度至少需要包含 magic bytes (4 bytes)
    if (data.length < magicBytes.length) {
      return false;
    }

    // 检查 magic bytes
    for (int i = 0; i < magicBytes.length; i++) {
      if (data[i] != magicBytes[i]) {
        return false;
      }
    }

    return true;
  }

  /// 从制造商数据中解析设备信息
  static SolutionLTDeviceInfo? parseDeviceInfo(int companyId, List<int> data) {
    if (!validateManufacturerData(data)) {
      return null;
    }

    return SolutionLTDeviceInfo(
      companyId: companyId,
      deviceType: data.length > 4 ? data[4] : deviceTypeGeneric,
      protocolVersion: data.length > 5 ? data[5] : 1,
      rawData: data,
    );
  }
}

/// SolutionLT 设备信息
class SolutionLTDeviceInfo {
  final int companyId;
  final int deviceType;
  final int protocolVersion;
  final List<int> rawData;

  const SolutionLTDeviceInfo({
    required this.companyId,
    required this.deviceType,
    required this.protocolVersion,
    required this.rawData,
  });

  String get deviceTypeName {
    switch (deviceType) {
      case SolutionLTDeviceIdentifier.deviceTypeGeneric:
        return 'Generic';
      case SolutionLTDeviceIdentifier.deviceTypeSensor:
        return 'Sensor';
      case SolutionLTDeviceIdentifier.deviceTypeController:
        return 'Controller';
      case SolutionLTDeviceIdentifier.deviceTypeGateway:
        return 'Gateway';
      default:
        return 'Unknown';
    }
  }

  @override
  String toString() {
    return 'SolutionLTDeviceInfo(type: $deviceTypeName, protocol: v$protocolVersion)';
  }
}

class BleDeviceFilter {
  // 服务 UUID 过滤（可选）
  final List<String>? serviceUuids;

  // 设备名称前缀过滤（可选）
  final List<String>? namePrefix;

  // 设备名称包含过滤（可选）
  final List<String>? nameContains;

  // 制造商数据过滤（可选）- 旧的通用过滤方式
  final List<int>? manufacturerDataPrefix;

  // RSSI 最小值过滤（信号强度）
  final int? minRssi;

  // ============ 新增：SolutionLT 专属设备过滤 ============

  /// 是否只显示 SolutionLT 设备（带有 "SLTC" 标记的设备）
  final bool onlySolutionLTDevices;

  /// 允许的 SolutionLT 设备类型（为空时允许所有类型）
  final List<int>? allowedDeviceTypes;

  /// 允许的制造商公司 ID 列表（为空时使用默认 SolutionLT 公司 ID）
  final List<int>? allowedCompanyIds;

  const BleDeviceFilter({
    this.serviceUuids,
    this.namePrefix,
    this.nameContains,
    this.manufacturerDataPrefix,
    this.minRssi,
    this.onlySolutionLTDevices = false, // 默认只扫描 SolutionLT 设备
    this.allowedDeviceTypes,
    this.allowedCompanyIds,
  });

  // 检查设备是否符合过滤条件
  bool matches(ScanResult result) {
    final device = result.device;
    final advertisementData = result.advertisementData;

    // ============ 只保留 BLE 设备，过滤经典蓝牙 ============
    // BLE 设备特征：有广播数据、设备类型为 LE
    // 经典蓝牙设备通常没有广播数据或设备类型为 BR/EDR
    if (!_isBleDevice(result)) {
      debugPrint(
          '[BleDeviceFilter] 过滤非 BLE 设备: ${device.platformName} (${device.remoteId})');
      return false;
    }

    // RSSI 过滤
    if (minRssi != null && result.rssi < minRssi!) {
      return false;
    }

    // ============ SolutionLT 设备过滤（优先级最高） ============
    if (onlySolutionLTDevices) {
      final sltInfo = _extractSolutionLTInfo(advertisementData);
      if (sltInfo == null) {
        // 不是 SolutionLT 设备，直接过滤掉
        debugPrint(
            '[BleDeviceFilter] 过滤非 SolutionLT 设备: ${device.platformName} (${device.remoteId})');
        return false;
      }

      // 检查设备类型
      if (allowedDeviceTypes != null &&
          allowedDeviceTypes!.isNotEmpty &&
          !allowedDeviceTypes!.contains(sltInfo.deviceType)) {
        debugPrint('[BleDeviceFilter] 过滤不允许的设备类型: ${sltInfo.deviceTypeName}');
        return false;
      }

      debugPrint(
          '[BleDeviceFilter] 发现 SolutionLT 设备: ${device.platformName} - $sltInfo');
      // SolutionLT 设备验证通过，直接返回 true（跳过其他过滤条件）
      return true;
    }

    // ============ 以下是传统过滤逻辑（当 onlySolutionLTDevices = false 时执行） ============

    // 设备名称过滤
    final deviceName = device.platformName;
    if (deviceName.isEmpty) {
      // 如果设置了名称过滤，则排除无名设备
      if (namePrefix != null || nameContains != null) {
        return false;
      }
    } else {
      // 名称前缀过滤
      if (namePrefix != null && namePrefix!.isNotEmpty) {
        bool matchPrefix = false;
        for (var prefix in namePrefix!) {
          if (deviceName.startsWith(prefix)) {
            matchPrefix = true;
            break;
          }
        }
        if (!matchPrefix) return false;
      }

      // 名称包含过滤
      if (nameContains != null && nameContains!.isNotEmpty) {
        bool matchContains = false;
        for (var keyword in nameContains!) {
          if (deviceName.contains(keyword)) {
            matchContains = true;
            break;
          }
        }
        if (!matchContains) return false;
      }
    }

    // 服务 UUID 过滤
    if (serviceUuids != null && serviceUuids!.isNotEmpty) {
      bool hasMatchingService = false;
      for (var serviceUuid in serviceUuids!) {
        if (advertisementData.serviceUuids.any(
          (uuid) => uuid.toString().toLowerCase() == serviceUuid.toLowerCase(),
        )) {
          hasMatchingService = true;
          break;
        }
      }
      if (!hasMatchingService) return false;
    }

    // 制造商数据过滤
    if (manufacturerDataPrefix != null && manufacturerDataPrefix!.isNotEmpty) {
      if (advertisementData.manufacturerData.isEmpty) {
        return false;
      }
      bool hasMatchingManufacturer = false;
      for (var entry in advertisementData.manufacturerData.entries) {
        final data = entry.value;
        if (data.length >= manufacturerDataPrefix!.length) {
          bool matches = true;
          for (int i = 0; i < manufacturerDataPrefix!.length; i++) {
            if (data[i] != manufacturerDataPrefix![i]) {
              matches = false;
              break;
            }
          }
          if (matches) {
            hasMatchingManufacturer = true;
            break;
          }
        }
      }
      if (!hasMatchingManufacturer) return false;
    }

    return true;
  }

  /// 从广播数据中提取 SolutionLT 设备信息
  SolutionLTDeviceInfo? _extractSolutionLTInfo(
      AdvertisementData advertisementData) {
    if (advertisementData.manufacturerData.isEmpty) {
      return null;
    }

    // 确定允许的公司 ID 列表
    final validCompanyIds =
        allowedCompanyIds ?? [SolutionLTDeviceIdentifier.companyId];

    for (var entry in advertisementData.manufacturerData.entries) {
      final companyId = entry.key;
      final data = entry.value;

      // 检查公司 ID 是否在允许列表中
      if (!validCompanyIds.contains(companyId)) {
        continue;
      }

      // 尝试解析 SolutionLT 设备信息
      final info = SolutionLTDeviceIdentifier.parseDeviceInfo(companyId, data);
      if (info != null) {
        return info;
      }
    }

    return null;
  }

  /// 判断是否为 BLE 设备（过滤经典蓝牙）
  ///
  /// BLE 设备特征：
  /// 1. 有有效的广播数据（connectable、serviceUuids、manufacturerData 等）
  /// 2. 通过 BLE 扫描发现的设备通常都是 BLE 设备
  /// 3. 经典蓝牙设备一般不会出现在 BLE 扫描结果中，但某些双模设备可能会
  bool _isBleDevice(ScanResult result) {
    // ============ iOS 特殊处理 ============
    // iOS 的 CoreBluetooth (CBCentralManager) 底层只扫描 BLE/LE 设备，
    // 经典蓝牙 (BR/EDR) 设备根本不会出现在扫描结果中，无需额外判断。
    //
    // 更重要的是：iOS 对广播数据的暴露有严格限制，
    // 以下字段在 iOS 上经常为空，即使设备本身有广播这些数据：
    //   - advName：iOS 前台可能有，后台扫描通常没有
    //   - serviceUuids：除非用 withServices 参数指定，否则 iOS 不暴露
    //   - connectable：iOS 上通常为 false，即使设备可连接
    //   - txPowerLevel：iOS 通常不暴露
    // 如果用下方的多条件检查，合法的 BLE 设备会因广播数据被 iOS 过滤而误判为非 BLE 设备。
    if (Platform.isIOS) return true;

    final advertisementData = result.advertisementData;

    // 检查是否有任何 BLE 广播数据特征
    // BLE 设备通常至少有以下一项：
    // - 设备名称（通过广播获取）
    // - 服务 UUID
    // - 制造商数据
    // - 服务数据
    // - 可连接标志

    // 方法1: 检查是否有广播的本地名称
    if (advertisementData.advName.isNotEmpty) {
      return true;
    }

    // 方法2: 检查是否有服务 UUID（BLE 设备特有）
    if (advertisementData.serviceUuids.isNotEmpty) {
      return true;
    }

    // 方法3: 检查是否有制造商数据
    if (advertisementData.manufacturerData.isNotEmpty) {
      return true;
    }

    // 方法4: 检查是否有服务数据
    if (advertisementData.serviceData.isNotEmpty) {
      return true;
    }

    // 方法5: 检查是否可连接（BLE 广播标志）
    if (advertisementData.connectable) {
      return true;
    }

    // 方法6: 检查 TX Power Level（BLE 广播特有）
    if (advertisementData.txPowerLevel != null) {
      return true;
    }

    // 如果以上都没有，但设备有平台名称，可能是通过其他方式获取的
    // 这种情况下保守处理，认为是 BLE 设备
    if (result.device.platformName.isNotEmpty) {
      return true;
    }

    // 没有任何 BLE 特征，过滤掉
    return false;
  }

  /// 获取扫描结果中的 SolutionLT 设备信息（供外部使用）
  SolutionLTDeviceInfo? getSolutionLTDeviceInfo(ScanResult result) {
    return _extractSolutionLTInfo(result.advertisementData);
  }
}
