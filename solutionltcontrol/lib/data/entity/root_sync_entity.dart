import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';

abstract class RootSyncEntity extends BaseSyncEntity {
  //这条记录是针对哪个用户的
  String? userCode;

  ///巡检状态：0：新建（监测中）   1：监测完成
  int? dataStatus;

  int? syncStatus;

  int subDataCount = 0;

  RootSyncEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      super.version,
      this.userCode,
      this.dataStatus,
      this.syncStatus});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'userCode': userCode,
      //不要这个数量，因为这个不用插入到数据库
      if (!bDb) 'subDataCount': subDataCount,
      'dataStatus': dataStatus,
      'syncStatus': syncStatus
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    userCode = getMapValue(map, 'userCode');
    dataStatus = parseIntFromDynamic(getMapValue(map, 'dataStatus'));
    subDataCount = parseIntFromDynamic(getMapValue(map, 'subDataCount')) ?? 0;
    syncStatus = parseIntFromDynamic(getMapValue(map, 'syncStatus'));
  }
}
