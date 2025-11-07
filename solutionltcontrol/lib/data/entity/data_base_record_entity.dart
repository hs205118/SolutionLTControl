import 'base_entity.dart';

// 基础数据包实体类
abstract class DataBaseRecordEntity extends BaseEntity {
  String? userName;

  ///巡检状态：0：新建（监测中）   1：监测完成
  int? dataStatue;

  DataBaseRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.userName,
    this.dataStatue = 0,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'userName': userName,
      'dataStatue': dataStatue,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    userName = map['userName'];
    dataStatue = map['dataStatue'];
  }
}
