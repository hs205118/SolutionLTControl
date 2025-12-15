import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';

// 基础数据包实体类
abstract class DataBasePacketEntity extends BaseSyncEntity {
  int? decimalPlaces;
  double? value;

  DataBasePacketEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    super.version,
    this.decimalPlaces,
    this.value,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'decimalPlaces': decimalPlaces,
      'value': value,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    decimalPlaces = parseIntFromDynamic(getMapValue(map, 'decimalPlaces'));
    value = parseDoubleFromDynamic(getMapValue(map, 'value'));
  }

  // 辅助函数：将动态类型安全转换为 double
  double? parseDoubleFromDynamic(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}
