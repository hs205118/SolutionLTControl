/// 上传响应结果
class UploadResponseId {
  final String uId;
  final int version;
  final String? tableName;
  UploadResponseId({required this.uId, required this.version, this.tableName});

  factory UploadResponseId.fromJson(Map<String, dynamic> json) {
    return UploadResponseId(
      uId: json['UId'] as String? ?? '',
      version: json['Version'] as int,
      tableName: json['TableName'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'UId': uId,
      'Version': version,
      if (tableName != null) 'TableName': tableName
    };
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
    // 解析 successIds
    List<UploadResponseId> successIds = [];
    if (json['SuccessRecordUIds'] != null) {
      final successList = json['SuccessRecordUIds'] as List<dynamic>;
      successIds = successList
          .map(
              (item) => UploadResponseId.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    // 解析 failedIds
    List<UploadResponseId> failedIds = [];
    if (json['FailedRecordUIds'] != null) {
      final failedList = json['FailedRecordUIds'] as List<dynamic>;
      failedIds = failedList
          .map(
              (item) => UploadResponseId.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    return UploadResponse(
      success: json['Success'] as bool? ?? false,
      message: json['Message'] as String? ?? '',
      successRecordUIds: successIds,
      failedRecordUIds: failedIds,
      newCount: json['NewCount'] as int? ?? 0,
      updatedCount: json['UpdatedCount'] as int? ?? 0,
      skippedCount: json['SkippedCount'] as int? ?? 0,
      errorCount: json['ErrorCount'] as int? ?? 0,
      totalCount: json['TotalCount'] as int? ?? 0,
    );
  }

  int get successCount => successRecordUIds.length;
  int get failedCount => failedRecordUIds.length;
  bool get hasFailures => failedRecordUIds.isNotEmpty;
}
