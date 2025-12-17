import 'package:solutionltcontrol/data/entity/root_sync_entity.dart';

/// 删除记录实体
/// 用于记录被删除的数据，以便同步到服务器
class DataDeletedRecordEntity extends RootSyncEntity {
  /// 被删除记录的 UID
  String? recordUid;

  /// 被删除记录所属的表名
  String? tableName;

  DataDeletedRecordEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    super.version,
    super.userCode,
    super.dataStatus,
    super.syncStatus,
    this.recordUid,
    this.tableName,
  });

  factory DataDeletedRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataDeletedRecordEntity();
    entity.fromMap(map);
    return entity;
  }

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'recordUid': recordUid,
      'tableName': tableName,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    recordUid = getMapValue(map, 'recordUid');
    tableName = getMapValue(map, 'tableName');
  }

  @override
  String toString() {
    return 'DataDeletedRecordEntity{uid: $uid, recordUid: $recordUid, tableName: $tableName, userCode: $userCode, syncStatus: $syncStatus}';
  }
}
