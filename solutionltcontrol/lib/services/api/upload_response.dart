/// 上传响应结果
class UploadResponse {
  final bool success;
  final String message;
  final List<String> successIds;
  final List<String> failedIds;
  final int totalCount;

  UploadResponse({
    required this.success,
    required this.message,
    this.successIds = const [],
    this.failedIds = const [],
    this.totalCount = 0,
  });

  factory UploadResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>?;
    return UploadResponse(
      success: json['success'] as bool? ?? false,
      message: json['message'] as String? ?? '',
      successIds: data != null && data['successIds'] != null
          ? List<String>.from(data['successIds'])
          : [],
      failedIds: data != null && data['failedIds'] != null
          ? List<String>.from(data['failedIds'])
          : [],
      totalCount: data?['totalCount'] as int? ?? 0,
    );
  }

  int get successCount => successIds.length;
  int get failedCount => failedIds.length;
  bool get hasFailures => failedIds.isNotEmpty;
}
