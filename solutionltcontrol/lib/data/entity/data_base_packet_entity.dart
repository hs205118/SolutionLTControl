import 'base_entity.dart';

// 基础数据包实体类
abstract class DataBasePacketEntity extends BaseEntity {
  int? decimalPlaces;
  double? value;

  DataBasePacketEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.decimalPlaces,
    this.value,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'decimalPlaces': decimalPlaces,
      'value': value,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    decimalPlaces = map['decimalPlaces'];
    value = map['value']?.toDouble();
  }
}
