import 'base_entity.dart';

// 基础数据包实体类
abstract class DataBaseRecordEntity extends BaseEntity {
  int? mtCode;
  String? mtName;
  int? uniteCode;
  String? uniteName;

  DataBaseRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.mtCode,
    this.mtName,
    this.uniteCode,
    this.uniteName,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'mtCode': mtCode,
      'mtName': mtName,
      'uniteCode': uniteCode,
      'uniteName': uniteName,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    mtCode = map['mtCode'];
    mtName = map['mtName'];
    uniteCode = map['uniteCode'];
    uniteName = map['uniteName'];
  }
}
