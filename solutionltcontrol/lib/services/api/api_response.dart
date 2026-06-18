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
    final success = json['success'] ?? json['Success'];
    final message = json['message'] ?? json['Message'];
    final data = json['data'] ?? json['Data'];
    final errorMessage = json['errorMessage'] ?? json['ErrorMessage'];
    return ApiResponse<T>(
      success: success as bool? ?? false,
      message: message?.toString() ?? '',
      data: data != null && dataParser != null ? dataParser(data) : null,
      errorMessage: errorMessage?.toString(),
    );
  }

  bool get isSuccess => success;
  bool get hasError => !success || errorMessage != null;
}
