// 获取最新的设备数据

import 'package:flutter/material.dart';

import '../../../data/repositories/alarm_config.dart';

// 辅助方法：根据告警配置获取颜色
Color getAlarmColor(double value, AlarmConfig? config, ColorScheme scheme) {
  if (config == null) {
    return scheme.onSurface; // 默认颜色
  }

  // 检查是否超过最大值
  if (config.enableMaxAlarm && value >= config.maxValue) {
    return parseColor(config.maxAlarmColor, scheme.error);
  }

  // 检查是否低于最小值
  if (config.enableMinAlarm && value <= config.minValue) {
    return parseColor(config.minAlarmColor, scheme.primary);
  }

  return scheme.onSurface; // 正常范围内的颜色
}

// 解析颜色字符串
Color parseColor(String colorStr, Color defaultColor) {
  try {
    final hexColor = colorStr.replaceAll('#', '');
    if (hexColor.length == 6) {
      return Color(int.parse('FF$hexColor', radix: 16));
    } else if (hexColor.length == 8) {
      return Color(int.parse(hexColor, radix: 16));
    }
  } catch (e) {
    // 解析失败返回默认颜色
  }
  return defaultColor;
}

String formatValue(double value, int decimalPlaces) {
  return value.toStringAsFixed(decimalPlaces);
}

String formatUnitMaterial(String unitName, String material) {
  final trimmedUnit = unitName.trim();
  final trimmedMaterial = material.trim();
  if (trimmedMaterial.isEmpty) return trimmedUnit;
  if (trimmedUnit.isEmpty || trimmedUnit == trimmedMaterial) {
    return trimmedMaterial;
  }
  return '$trimmedMaterial $trimmedUnit';
}
