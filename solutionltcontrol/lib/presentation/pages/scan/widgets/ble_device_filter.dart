// 蓝牙设备过滤配置
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class BleDeviceFilter {
  // 服务 UUID 过滤（可选）
  final List<String>? serviceUuids;

  // 设备名称前缀过滤（可选）
  final List<String>? namePrefix;

  // 设备名称包含过滤（可选）
  final List<String>? nameContains;

  // 制造商数据过滤（可选）
  final List<int>? manufacturerDataPrefix;

  // RSSI 最小值过滤（信号强度）
  final int? minRssi;

  const BleDeviceFilter({
    this.serviceUuids,
    this.namePrefix,
    this.nameContains,
    this.manufacturerDataPrefix,
    this.minRssi,
  });

  // 检查设备是否符合过滤条件
  bool matches(ScanResult result) {
    final device = result.device;
    final advertisementData = result.advertisementData;

    // RSSI 过滤
    if (minRssi != null && result.rssi < minRssi!) {
      return false;
    }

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
}
