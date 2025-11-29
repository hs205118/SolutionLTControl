/// 上传响应结果
class UploadResponseId {
  final String uId;
  final int version;
  UploadResponseId({required this.uId, required this.version});

  factory UploadResponseId.fromJson(Map<String, dynamic> json) {
    return UploadResponseId(
      uId: json['uId'] as String? ?? '',
      version: json['version'] as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {'uId': uId, 'version': version};
  }
}

class UploadResponse {
  final bool success;
  final int newCount;
  final int updatedCount;
  final int skippedCount;
  final int errorCount;
  final int totalCount;
  final String message;
  final List<UploadResponseId> successRecordUIds;
  final List<UploadResponseId> failedRecordUIds;

  UploadResponse({
    required this.success,
    this.newCount = 0,
    this.updatedCount = 0,
    this.skippedCount = 0,
    this.errorCount = 0,
    this.totalCount = 0,
    this.message = '',
    this.successRecordUIds = const [],
    this.failedRecordUIds = const [],
  });

  factory UploadResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>?;

    // 解析 successIds
    List<UploadResponseId> successIds = [];
    if (data != null && data['successIds'] != null) {
      final successList = data['successIds'] as List<dynamic>;
      successIds = successList
          .map(
              (item) => UploadResponseId.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    // 解析 failedIds
    List<UploadResponseId> failedIds = [];
    if (data != null && data['failedIds'] != null) {
      final failedList = data['failedIds'] as List<dynamic>;
      failedIds = failedList
          .map(
              (item) => UploadResponseId.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    return UploadResponse(
      success: json['success'] as bool? ?? false,
      message: json['message'] as String? ?? '',
      successRecordUIds: successIds,
      failedRecordUIds: failedIds,
      totalCount: data?['totalCount'] as int? ?? 0,
    );
  }

  int get successCount => successRecordUIds.length;
  int get failedCount => failedRecordUIds.length;
  bool get hasFailures => failedRecordUIds.isNotEmpty;
}
