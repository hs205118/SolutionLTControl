import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rxdart/rxdart.dart';

class UnitConfig {
  final int unitCode;
  final String unitName;
  final String unitName2;
  final String material;
  final String material2;

  UnitConfig({
    required this.unitCode,
    required this.unitName,
    required this.unitName2,
    required this.material,
    required this.material2,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnitConfig &&
          runtimeType == other.runtimeType &&
          unitCode == other.unitCode &&
          unitName == other.unitName &&
          unitName2 == other.unitName2 &&
          material == other.material &&
          material2 == other.material2;

  factory UnitConfig.fromJson(Map<String, dynamic> json) => UnitConfig(
    unitCode: json['UnitCode'] as int? ?? 0,
    unitName: json['UnitName'] as String? ?? "",
    unitName2: json['Name2'] as String? ?? "",
    material: json['Material'] as String? ?? "",
    material2: json['Material2'] as String? ?? "",
  );

  Map<String, dynamic> toJson() => {
    'UnitCode': unitCode,
    'UnitName': unitName,
    'Name2': unitName2,
    'Material': material,
    'Material2': material2,
  };
}

class DeviceConfig {
  final int deviceCode;
  final String deviceName;
  final String deviceName2;
  final List<UnitConfig> listUnit;

  final bool enableMaxAlarm;
  final double maxValue;
  final String maxAlarmColor;

  final bool enableMinAlarm;
  final double minValue;
  final String minAlarmColor;

  DeviceConfig({
    required this.deviceCode,
    required this.deviceName,
    required this.deviceName2,
    required this.listUnit,
    required this.enableMaxAlarm,
    required this.maxValue,
    required this.maxAlarmColor,
    required this.enableMinAlarm,
    required this.minValue,
    required this.minAlarmColor,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceConfig &&
          runtimeType == other.runtimeType &&
          deviceCode == other.deviceCode &&
          deviceName == other.deviceName &&
          deviceName2 == other.deviceName2 &&
          _listEquals(listUnit, other.listUnit) &&
          enableMaxAlarm == other.enableMaxAlarm &&
          maxValue == other.maxValue &&
          maxAlarmColor == other.maxAlarmColor &&
          enableMinAlarm == other.enableMinAlarm &&
          minValue == other.minValue &&
          minAlarmColor == other.minAlarmColor;

  bool _listEquals(List<UnitConfig> a, List<UnitConfig> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  factory DeviceConfig.fromJson(Map<String, dynamic> json) => DeviceConfig(
    deviceCode: json['DeviceCode'] as int? ?? 0,
    deviceName: json['DeviceName'] as String? ?? "",
    deviceName2: json['DevName2'] as String? ?? "",
    listUnit: (json['ListUnit'] as List? ?? [])
        .map((e) => UnitConfig.fromJson(e as Map<String, dynamic>))
        .toList(),
    enableMaxAlarm: json['EnableMaxAlarm'] as bool? ?? false,
    maxValue: (json['MaxValue'] as num?)?.toDouble() ?? 0,
    maxAlarmColor: json['MaxAlarmColor'] as String? ?? "",
    enableMinAlarm: json['EnableMinAlarm'] as bool? ?? false,
    minValue: (json['MinValue'] as num?)?.toDouble() ?? 0,
    minAlarmColor: json['MinAlarmColor'] as String? ?? "",
  );

  Map<String, dynamic> toJson() => {
    'DeviceCode': deviceCode,
    'DeviceName': deviceName,
    'DevName2': deviceName2,
    'ListUnit': listUnit.map((e) => e.toJson()).toList(),
    'EnableMaxAlarm': enableMaxAlarm,
    'MaxValue': maxValue,
    'MaxAlarmColor': maxAlarmColor,
    'EnableMinAlarm': enableMinAlarm,
    'MinValue': minValue,
    'MinAlarmColor': minAlarmColor,
  };
}

class SettingsConfig {
  final String urlServer;
  final List<DeviceConfig> deviceList;
  final String? language;
  final int? themeIndex;

  SettingsConfig({
    required this.urlServer,
    required this.deviceList,
    this.language,
    this.themeIndex,
  });

  factory SettingsConfig.fromJson(Map<String, dynamic> json) => SettingsConfig(
    urlServer: json['UrlServer'] as String? ?? '',
    deviceList: (json['ListDevices'] as List? ?? [])
        .map((e) => DeviceConfig.fromJson(e as Map<String, dynamic>))
        .toList(),
    language: json['language'],
    themeIndex: json['themeIndex'],
  );

  Map<String, dynamic> toJson() => {
    'UrlServer': urlServer,
    'ListDevices': deviceList.map((e) => e.toJson()).toList(),
    'language': language,
    'themeIndex': themeIndex,
  };

  SettingsConfig copyWith({
    String? urlServer,
    List<DeviceConfig>? deviceList,
    String? language,
    int? themeIndex,
  }) {
    return SettingsConfig(
      urlServer: urlServer ?? this.urlServer,
      deviceList: deviceList ?? this.deviceList,
      language: language ?? this.language,
      themeIndex: themeIndex ?? this.themeIndex,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SettingsConfig &&
          runtimeType == other.runtimeType &&
          urlServer == other.urlServer &&
          _listEquals(deviceList, other.deviceList) &&
          language == other.language &&
          themeIndex == other.themeIndex;

  bool _listEquals(List<DeviceConfig> a, List<DeviceConfig> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      urlServer.hashCode ^
      deviceList.hashCode ^
      language.hashCode ^
      themeIndex.hashCode;
}
