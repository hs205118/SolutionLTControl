/// 时间：2026-07-16 详细注释：抽出手机端到服务端的递归字段名转换契约；
/// 影响所有同步上传 JSON，关键原因是 Record 中的 packets 必须转成服务端识别的
/// Packets，独立函数可让这条跨端契约被单元测试直接锁定。
Map<String, dynamic> mapToServerPayload(Map<String, dynamic> data) {
  final result = <String, dynamic>{};
  data.forEach((key, value) {
    if (key.isEmpty) {
      result[key] = value;
      return;
    }
    final serverKey = key[0].toUpperCase() + key.substring(1);
    if (value is List) {
      result[serverKey] = value.map((item) {
        if (item is Map) {
          return mapToServerPayload(Map<String, dynamic>.from(item));
        }
        return item;
      }).toList();
    } else if (value is Map) {
      result[serverKey] = mapToServerPayload(Map<String, dynamic>.from(value));
    } else {
      result[serverKey] = value;
    }
  });
  return result;
}
