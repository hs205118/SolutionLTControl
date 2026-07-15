import 'package:solutionltcontrol/core/utils/log.dart';

/// 分页数据响应
class PagedResponse<T> {
  final bool success;
  final String message;
  final List<T> records;
  final int totalCount;
  final int page;
  final int pageSize;
  final bool hasMore;
  final String? lastRecordTime;
  final String? lastRecordUid;

  PagedResponse({
    required this.success,
    required this.message,
    this.records = const [],
    this.totalCount = 0,
    this.page = 0,
    this.pageSize = 100,
    this.hasMore = false,
    this.lastRecordTime,
    this.lastRecordUid,
  });

  factory PagedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromJsonT,
  ) {
    final dynamic dataRecords = json['Data'];

    List<T> records = [];

    // 检查 dataRecords 是否为 List
    if (dataRecords != null && dataRecords is List) {
      // 安全转换每个元素
      for (var item in dataRecords) {
        try {
          if (item is Map<String, dynamic>) {
            records.add(fromJsonT(item));
          } else if (item is Map) {
            // 处理 Map<dynamic, dynamic> 的情况
            final safeMap = Map<String, dynamic>.from(item);
            records.add(fromJsonT(safeMap));
          } else {
            Log.i('[PagedResponse] 跳过非Map元素: ${item.runtimeType}');
          }
        } catch (e, stackTrace) {
          Log.e(
            '[PagedResponse] 转换记录失败，data=$item',
            error: e,
            stackTrace: stackTrace,
          );
          // 可以选择继续或抛出异常
          // rethrow; // 如果需要中断
        }
      }
    } else {
      Log.i('[PagedResponse] Data 字段不是List: ${dataRecords?.runtimeType}');
    }
    return PagedResponse<T>(
      success: json['Success'] as bool? ?? false,
      message: json['Message'] as String? ?? '',
      records: records,
      totalCount: json['TotalCount'] as int? ?? 0,
      page: json['Page'] as int? ?? 0,
      pageSize: json['PageSize'] as int? ?? 100,
      hasMore: json['HasMore'] as bool? ?? false,
      lastRecordTime: json['LastRecordTime']?.toString(),
      lastRecordUid:
          (json['LastRecordUId'] ?? json['LastRecordUid'])?.toString(),
    );
  }
}
