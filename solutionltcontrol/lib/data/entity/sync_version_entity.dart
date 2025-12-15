import 'package:solutionltcontrol/data/entity/base_entity.dart';

///记录每个表当前已经同步了的时间
class SyncVersionEntity extends BaseEntity {
  String? tableName = '';
  DateTime? lastSyncTime;
  //哪个用户的
  String? userCode = '';

  String? syncType = '';

  SyncVersionEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      this.tableName,
      this.lastSyncTime,
      this.userCode,
      this.syncType});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'tableName': tableName,
      'lastSyncTime': lastSyncTime?.toIso8601String(),
      'userCode': userCode,
      'syncType': syncType
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    tableName = getMapValue(map, 'tableName');
    lastSyncTime = parseDateTime(getMapValue(map, 'lastSyncTime'));
    userCode = getMapValue(map, 'userCode');
    syncType = getMapValue(map, 'syncType');
  }

  factory SyncVersionEntity.fromMap(Map<String, dynamic> map) {
    final entity = SyncVersionEntity();
    entity.fromMap(map);
    return entity;
  }
}
