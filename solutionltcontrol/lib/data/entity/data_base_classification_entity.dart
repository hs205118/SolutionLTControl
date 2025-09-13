import 'base_entity.dart';

// 基础分类实体类
abstract class DataBaseClassificationEntity extends BaseEntity {
  int? userId;
  String? parentUId;
  String? name;
  int? order;

  DataBaseClassificationEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.userId,
    this.parentUId,
    this.name,
    this.order = 0,
  });

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    userId = map['userId'];
    parentUId = map['parentUId'];
    name = map['name'];
    order = map['order'] ?? 0;
  }
}
