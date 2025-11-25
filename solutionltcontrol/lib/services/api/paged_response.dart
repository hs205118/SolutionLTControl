/// 分页数据响应
class PagedResponse<T> {
  final bool success;
  final String message;
  final List<T> records;
  final int totalCount;
  final int page;
  final int pageSize;
  final bool hasMore;

  PagedResponse({
    required this.success,
    required this.message,
    this.records = const [],
    this.totalCount = 0,
    this.page = 0,
    this.pageSize = 100,
    this.hasMore = false,
  });

  factory PagedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromJsonT,
  ) {
    final data = json['data'] as Map<String, dynamic>?;
    final recordsList = data?['records'] as List?;

    return PagedResponse<T>(
      success: json['success'] as bool? ?? false,
      message: json['message'] as String? ?? '',
      records: recordsList
              ?.map((e) => fromJsonT(e as Map<String, dynamic>))
              .toList() ??
          [],
      totalCount: data?['totalCount'] as int? ?? 0,
      page: data?['page'] as int? ?? 0,
      pageSize: data?['pageSize'] as int? ?? 100,
      hasMore: data?['hasMore'] as bool? ?? false,
    );
  }
}
