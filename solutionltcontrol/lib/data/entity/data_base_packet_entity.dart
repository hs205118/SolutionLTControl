import 'base_entity.dart';

// 基础数据包实体类
abstract class DataBasePacketEntity extends BaseEntity {
  int? mtCode;
  String? mtName;
  int? uniteCode;
  String? uniteName;
  int? decimalPlaces;
  double? value;

  DataBasePacketEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.mtCode,
    this.mtName,
    this.uniteCode,
    this.uniteName,
    this.decimalPlaces,
    this.value,
  });

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    mtCode = map['mtCode'];
    mtName = map['mtName'];
    uniteCode = map['uniteCode'];
    uniteName = map['uniteName'];
    decimalPlaces = map['decimalPlaces'];
    value = map['value']?.toDouble();
  }
}
