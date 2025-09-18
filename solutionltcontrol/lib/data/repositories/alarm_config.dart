// alarm_config.dart - 预警配置数据模型
class AlarmConfig {
  final int deviceCode;
  final bool enableMaxAlarm;
  final double maxValue;
  final String maxAlarmColor;
  final bool enableMinAlarm;
  final double minValue;
  final String minAlarmColor;

  AlarmConfig({
    required this.deviceCode,
    required this.enableMaxAlarm,
    required this.maxValue,
    required this.maxAlarmColor,
    required this.enableMinAlarm,
    required this.minValue,
    required this.minAlarmColor,
  });

  Map<String, dynamic> toJson() => {
    'deviceCode': deviceCode,
    'enableMaxAlarm': enableMaxAlarm,
    'maxValue': maxValue,
    'maxAlarmColor': maxAlarmColor,
    'enableMinAlarm': enableMinAlarm,
    'minValue': minValue,
    'minAlarmColor': minAlarmColor,
  };

  factory AlarmConfig.fromJson(Map<String, dynamic> json) => AlarmConfig(
    deviceCode: json['deviceCode'],
    enableMaxAlarm: json['enableMaxAlarm'],
    maxValue: json['maxValue'],
    maxAlarmColor: json['maxAlarmColor'],
    enableMinAlarm: json['enableMinAlarm'],
    minValue: json['minValue'],
    minAlarmColor: json['minAlarmColor'],
  );
}
