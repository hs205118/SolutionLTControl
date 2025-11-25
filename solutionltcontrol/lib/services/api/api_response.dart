/// API 响应结果
class ApiResponse<T> {
  final bool success;
  final String message;
  final T? data;
  final String? errorMessage;

  ApiResponse({
    required this.success,
    required this.message,
    this.data,
    this.errorMessage,
  });

  factory ApiResponse.fromJson(
      Map<String, dynamic> json, T Function(dynamic)? dataParser) {
    return ApiResponse<T>(
      success: json['success'] as bool? ?? false,
      message: json['message'] as String? ?? '',
      data: json['data'] != null && dataParser != null
          ? dataParser(json['data'])
          : null,
      errorMessage: json['errorMessage'] as String?,
    );
  }

  bool get isSuccess => success;
  bool get hasError => !success || errorMessage != null;
}
