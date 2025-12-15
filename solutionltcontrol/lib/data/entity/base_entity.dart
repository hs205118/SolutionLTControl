import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';
import 'dart:typed_data';

// 基础实体类
abstract class BaseEntity {
  String uid;
  DateTime? createDateTime;
  DateTime? updateDateTime;
  int? isDeleted;

  BaseEntity({uid, createDateTime, updateDateTime, isDeleted})
      : uid = uid ?? const Uuid().v4(),
        createDateTime = createDateTime ?? DateTime.now(),
        updateDateTime = updateDateTime ?? DateTime.now(),
        isDeleted = isDeleted ?? 0;

  Map<String, dynamic> toMap(bool bDb) {
    return {
      'uid': uid,
      'createDateTime': createDateTime?.toIso8601String(),
      'updateDateTime': updateDateTime?.toIso8601String(),
      'isDeleted': isDeleted
    };
  }

  void fromMap(Map<String, dynamic> map) {
    uid = getMapValue(map, 'uid') ?? uid;
    createDateTime = parseDateTime(getMapValue(map, 'createDateTime'));
    updateDateTime = parseDateTime(getMapValue(map, 'updateDateTime'));
    isDeleted = parseIntFromDynamic(getMapValue(map, 'isDeleted'));
  }

  // 辅助函数：将动态类型安全转换为 int（支持 bool -> int 转换）
  @protected
  int? parseIntFromDynamic(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is bool) return value ? 1 : 0; // bool -> int 转换
    if (value is String) return int.tryParse(value);
    if (value is double) return value.toInt();
    return null;
  }

  // 辅助函数：大小写不敏感地获取 Map 中的值
  // 优先使用完全匹配，然后尝试首字母大写、全小写的变体
  @protected
  dynamic getMapValue(Map<String, dynamic> map, String key) {
    // 1. 完全匹配（优先）
    if (map.containsKey(key)) {
      return map[key];
    }

    // 2. 首字母大写（如 uid -> Uid）
    final capitalizedKey = key[0].toUpperCase() + key.substring(1);
    if (map.containsKey(capitalizedKey)) {
      return map[capitalizedKey];
    }

    // 3. 全小写
    final lowerKey = key.toLowerCase();
    if (map.containsKey(lowerKey)) {
      return map[lowerKey];
    }

    // 4. 大小写不敏感搜索（作为最后手段）
    for (var mapKey in map.keys) {
      if (mapKey.toLowerCase() == lowerKey) {
        return map[mapKey];
      }
    }

    return null;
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

  // 辅助函数：安全地将动态类型转换为 Uint8List（支持 Base64 字符串解码）
  @protected
  Uint8List? parseUint8List(dynamic value) {
    if (value == null) return null;
    if (value is Uint8List) return value;
    if (value is List<int>) return Uint8List.fromList(value);
    if (value is String) {
      try {
        // 尝试从 Base64 字符串解码
        return base64Decode(value);
      } catch (e) {
        debugPrint('Failed to decode Base64 string: $e');
        return null;
      }
    }
    return null;
  }
}
