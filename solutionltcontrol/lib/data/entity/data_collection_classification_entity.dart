import 'data_base_classification_entity.dart';

// 数据采集分类实体
class DataCollectionClassificationEntity extends DataBaseClassificationEntity {
  DataCollectionClassificationEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    super.userId,
    super.parentUId,
    super.name,
    super.order,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'createTime': createTime?.toIso8601String(),
      'updateTime': updateTime?.toIso8601String(),
      'deleteFlag': deleteFlag,
      'userId': userId,
      'parentUId': parentUId,
      'name': name,
      'order': order,
    };
  }

  factory DataCollectionClassificationEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionClassificationEntity();
    entity.fromMap(map);
    return entity;
  }
}
