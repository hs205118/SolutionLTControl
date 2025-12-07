import 'package:solutionltcontrol/data/entity/root_sync_entity.dart';

// 基础数据包实体类
abstract class DataBaseRecordEntity extends RootSyncEntity {
  DataBaseRecordEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      super.version,
      super.userCode,
      super.dataStatus = 0,
      super.syncStatus = 0});
}
