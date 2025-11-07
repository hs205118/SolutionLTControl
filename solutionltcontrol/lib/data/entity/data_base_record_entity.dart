import 'base_entity.dart';

// 基础数据包实体类
abstract class DataBaseRecordEntity extends BaseEntity {
  String? userName;

  ///巡检状态：0：新建（监测中）   1：监测完成
  int? syncStatus;

  DataBaseRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.userName,
    this.syncStatus = 0,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'userName': userName,
      'syncStatus': syncStatus,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    userName = map['userName'];
    syncStatus = map['syncStatus'];
  }
}
