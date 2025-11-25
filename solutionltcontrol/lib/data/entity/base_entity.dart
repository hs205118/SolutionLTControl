import 'package:uuid/uuid.dart';

// 基础实体类
abstract class BaseEntity {
  String uid;
  DateTime? createTime;
  DateTime? updateTime;
  int? isDeleted;

  BaseEntity({uid, createTime, updateTime, isDeleted})
      : uid = uid ?? const Uuid().v4(),
        createTime = createTime ?? DateTime.now(),
        updateTime = updateTime ?? DateTime.now(),
        isDeleted = isDeleted ?? 0;

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'createTime': createTime?.toIso8601String(),
      'updateTime': updateTime?.toIso8601String(),
      'isDeleted': isDeleted
    };
  }

  void fromMap(Map<String, dynamic> map) {
    uid = map['uid'];
    createTime = parseDateTime(map['createTime']);
    updateTime = parseDateTime(map['updateTime']);
    isDeleted = map['isDeleted'];
  }

  // 辅助函数，用于安全地解析 DateTime
  DateTime? parseDateTime(dynamic value) {
    if (value == null) return null;
    // 如果是整数（时间戳）
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    // 如果是字符串
    if (value is String) {
      return DateTime.tryParse(value); // 使用 tryParse 避免因格式错误而崩溃
    }
    return null;
  }
}
