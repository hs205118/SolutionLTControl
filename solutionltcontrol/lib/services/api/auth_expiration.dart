const String authExpiredMessage = '认证过期，请重新登录';

class AuthExpiredException implements Exception {
  final String message;

  const AuthExpiredException([this.message = authExpiredMessage]);

  @override
  String toString() => message;
}

bool isAuthExpiredResponse(int statusCode, {String? message}) {
  if (statusCode == 401) return true;

  final normalized = (message ?? '').toLowerCase();
  return normalized.contains('token expired') ||
      normalized.contains('expired token') ||
      normalized.contains('invalid or expired token') ||
      normalized.contains('认证过期') ||
      normalized.contains('认证已过期') ||
      normalized.contains('登录过期') ||
      normalized.contains('登录已过期');
}
