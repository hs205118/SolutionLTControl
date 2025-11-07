import 'base_entity.dart';

// 基础数据包实体类
abstract class DataBaseRecordEntity extends BaseEntity {
  String? userName;
  int subDataCount = 0;

  ///巡检状态：0：新建（监测中）   1：监测完成
  int? dataStatus;

  DataBaseRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.userName,
    this.subDataCount = 0,
    this.dataStatus = 0,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'userName': userName,
      //不要这个数量，因为这个不用插入到数据库
      //'subDataCount': subDataCount,
      'dataStatus': dataStatus,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    userName = map['userName'];
    subDataCount = map['subDataCount'] ?? 0;
    dataStatus = map['dataStatus'];
  }
}
