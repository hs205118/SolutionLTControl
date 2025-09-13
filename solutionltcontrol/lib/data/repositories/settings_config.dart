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

  SettingsConfig({required this.urlServer, required this.deviceList});

  factory SettingsConfig.fromJson(Map<String, dynamic> json) => SettingsConfig(
    urlServer: json['UrlServer'] as String? ?? '',
    deviceList: (json['ListDevices'] as List? ?? [])
        .map((e) => DeviceConfig.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'UrlServer': urlServer,
    'ListDevices': deviceList.map((e) => e.toJson()).toList(),
  };
}
