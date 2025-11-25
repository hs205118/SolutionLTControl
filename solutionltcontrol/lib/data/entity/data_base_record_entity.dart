import 'package:solutionltcontrol/data/entity/root_sync_entity.dart';

// 基础数据包实体类
abstract class DataBaseRecordEntity extends RootSyncEntity {
  DataBaseRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.isDeleted,
    super.userName,
    super.dataStatus = 0,
  });
}
