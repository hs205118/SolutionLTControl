// ignore_config.dart - 忽略配置数据模型
class IgnoreConfig {
  final int deviceCode;
  final bool enableMaxIgnore;
  final double maxValue;
  final bool enableMinIgnore;
  final double minValue;

  IgnoreConfig({
    required this.deviceCode,
    required this.enableMaxIgnore,
    required this.maxValue,
    required this.enableMinIgnore,
    required this.minValue,
  });

  Map<String, dynamic> toJson() => {
    'deviceCode': deviceCode,
    'enableMaxIgnore': enableMaxIgnore,
    'maxValue': maxValue,
    'enableMinIgnore': enableMinIgnore,
    'minValue': minValue,
  };

  factory IgnoreConfig.fromJson(Map<String, dynamic> json) => IgnoreConfig(
    deviceCode: json['deviceCode'],
    enableMaxIgnore: json['enableMaxIgnore'],
    maxValue: json['maxValue'],
    enableMinIgnore: json['enableMinIgnore'],
    minValue: json['minValue'],
  );
}
