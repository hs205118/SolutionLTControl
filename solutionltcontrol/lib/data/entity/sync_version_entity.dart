import 'package:solutionltcontrol/data/entity/base_entity.dart';

///记录每个表当前已经同步了的时间
class SyncVersionEntity extends BaseEntity {
  String? tableName = '';
  DateTime? lastSyncTime;

  SyncVersionEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      this.tableName,
      this.lastSyncTime});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'tableName': tableName,
      'lastSyncTime': lastSyncTime
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    tableName = map['tableName'];
    lastSyncTime = map['lastSyncTime'];
  }

  factory SyncVersionEntity.fromMap(Map<String, dynamic> map) {
    final entity = SyncVersionEntity();
    entity.fromMap(map);
    return entity;
  }
}
