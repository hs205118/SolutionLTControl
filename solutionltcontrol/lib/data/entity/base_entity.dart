// 基础实体类
abstract class BaseEntity {
  String? uid;
  DateTime? createTime;
  DateTime? updateTime;
  int? deleteFlag;

  BaseEntity({this.uid, this.createTime, this.updateTime, this.deleteFlag});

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
