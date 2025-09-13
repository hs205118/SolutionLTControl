import 'base_entity.dart';

class DataCollectionRecordEntity extends BaseEntity {
  String? dataCollectionClassificationUId;

  DataCollectionRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.dataCollectionClassificationUId,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'createTime': createTime?.toIso8601String(),
      'updateTime': updateTime?.toIso8601String(),
      'deleteFlag': deleteFlag,
      'dataCollectionClassificationUId': dataCollectionClassificationUId,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataCollectionClassificationUId = map['dataCollectionClassificationUId'];
  }

  factory DataCollectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
