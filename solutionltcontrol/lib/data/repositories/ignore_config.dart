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

  // copyWith 方法，用于创建IgnoreConfig的新实例并修改部分属性
  IgnoreConfig copyWith({
    bool? enableMaxIgnore,
    double? maxValue,
    bool? enableMinIgnore,
    double? minValue,
  }) {
    return IgnoreConfig(
      deviceCode: deviceCode, // deviceCode通常不变
      enableMaxIgnore: enableMaxIgnore ?? this.enableMaxIgnore,
      maxValue: maxValue ?? this.maxValue,
      enableMinIgnore: enableMinIgnore ?? this.enableMinIgnore,
      minValue: minValue ?? this.minValue,
    );
  }

  factory IgnoreConfig.fromJson(Map<String, dynamic> json) => IgnoreConfig(
        deviceCode: json['deviceCode'],
        enableMaxIgnore: json['enableMaxIgnore'],
        maxValue: json['maxValue'],
        enableMinIgnore: json['enableMinIgnore'],
        minValue: json['minValue'],
      );
}
