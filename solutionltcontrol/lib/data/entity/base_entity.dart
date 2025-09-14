import 'package:uuid/uuid.dart';

// 基础实体类
abstract class BaseEntity {
  String? uid;
  DateTime? createTime;
  DateTime? updateTime;
  int? deleteFlag;

  BaseEntity({uid, createTime, updateTime, deleteFlag})
    : uid = uid ?? const Uuid().v4(),
      createTime = createTime ?? DateTime.now(),
      updateTime = updateTime ?? DateTime.now(),
      deleteFlag = deleteFlag ?? 0;

  Map<String, dynamic> toMap();

  void fromMap(Map<String, dynamic> map) {
    uid = map['uid'];
    createTime = map['createTime'] != null
        ? DateTime.parse(map['createTime'])
        : null;
    updateTime = map['updateTime'] != null
        ? DateTime.parse(map['updateTime'])
        : null;
    deleteFlag = map['deleteFlag'];
  }
}
