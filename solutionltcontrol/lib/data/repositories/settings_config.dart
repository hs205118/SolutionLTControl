class UnitConfig {
  final int code;
  final String name;
  final String name2;
  final String material;
  final String material2;

  UnitConfig({
    required this.code,
    required this.name,
    required this.name2,
    required this.material,
    required this.material2,
  });

  factory UnitConfig.fromJson(Map<String, dynamic> json) => UnitConfig(
    code: json['Code'],
    name: json['Name'],
    name2: json['Name2'],
    material: json['Material'],
    material2: json['Material2'],
  );

  Map<String, dynamic> toJson() => {
    'Code': code,
    'Name': name,
    'Name2': name2,
    'Material': material,
    'Material2': material2,
  };
}

class DeviceConfig {
  final String devName;
  final String devName2;
  final int code;
  final List<UnitConfig> unitList;
  final bool enableMaxAlarm;
  final double maxValue;
  final String maxAlarmColor;
  final bool enableMinAlarm;
  final double minValue;
  final String minAlarmColor;

  DeviceConfig({
    required this.devName,
    required this.devName2,
    required this.code,
    required this.unitList,
    required this.enableMaxAlarm,
    required this.maxValue,
    required this.maxAlarmColor,
    required this.enableMinAlarm,
    required this.minValue,
    required this.minAlarmColor,
  });

  factory DeviceConfig.fromJson(Map<String, dynamic> json) => DeviceConfig(
    devName: json['DevName'],
    devName2: json['DevName2'],
    code: json['Code'],
    unitList: (json['UnitLst'] as List)
        .map((e) => UnitConfig.fromJson(e))
        .toList(),
    enableMaxAlarm: json['EnableMaxAlarm'],
    maxValue: (json['MaxValue'] as num).toDouble(),
    maxAlarmColor: json['MaxAlarmColor'],
    enableMinAlarm: json['EnableMinAlarm'],
    minValue: (json['MinValue'] as num).toDouble(),
    minAlarmColor: json['MinAlarmColor'],
  );

  Map<String, dynamic> toJson() => {
    'DevName': devName,
    'DevName2': devName2,
    'Code': code,
    'UnitLst': unitList.map((e) => e.toJson()).toList(),
    'EnableMaxAlarm': enableMaxAlarm,
    'MaxValue': maxValue,
    'MaxAlarmColor': maxAlarmColor,
    'EnableMinAlarm': enableMinAlarm,
    'MinValue': minValue,
    'MinAlarmColor': minAlarmColor,
  };
}

class SettingsConfig {
  final List<DeviceConfig> deviceList;

  SettingsConfig({required this.deviceList});

  factory SettingsConfig.fromJson(Map<String, dynamic> json) => SettingsConfig(
    deviceList: (json['DeviceList'] as List)
        .map((e) => DeviceConfig.fromJson(e))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'DeviceList': deviceList.map((e) => e.toJson()).toList(),
  };
}
