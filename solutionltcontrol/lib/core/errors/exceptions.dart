abstract class AppException implements Exception {
  final String message;
  final String? code;

  const AppException(this.message, {this.code});

  @override
  String toString() =>
      'AppException: $message${code != null ? ' (Code: $code)' : ''}';
}

class CommunicationException extends AppException {
  const CommunicationException(super.message, {super.code});
}

class DataParsingException extends AppException {
  const DataParsingException(super.message, {super.code});
}

class StorageException extends AppException {
  const StorageException(super.message, {super.code});
}

class ConfigurationException extends AppException {
  const ConfigurationException(super.message, {super.code});
}
