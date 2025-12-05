import 'package:solutionltcontrol/data/entity/base_entity.dart';

///记录每个表当前已经同步了的时间
class SyncVersionEntity extends BaseEntity {
  String? tableName = '';
  DateTime? lastSyncTime;
  //哪个用户的
  String? userName = '';

  String? syncType = '';

  SyncVersionEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      this.tableName,
      this.lastSyncTime,
      this.userName,
      this.syncType});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'tableName': tableName,
      'lastSyncTime': lastSyncTime,
      'userName': userName,
      'syncType': syncType
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    tableName = map['tableName'];
    lastSyncTime = map['lastSyncTime'];
    userName = map['userName'];
    syncType = map['syncType'];
  }

  factory SyncVersionEntity.fromMap(Map<String, dynamic> map) {
    final entity = SyncVersionEntity();
    entity.fromMap(map);
    return entity;
  }
}
