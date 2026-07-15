import 'dart:convert';
import 'dart:io';

class LogPreview {
  final String content;
  final bool truncated;

  const LogPreview({required this.content, required this.truncated});
}

class LogPreviewReader {
  static Future<LogPreview> read(
    File file, {
    required int maxBytes,
  }) async {
    if (maxBytes <= 0) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'must be positive');
    }
    final length = await file.length();
    final start = length > maxBytes ? length - maxBytes : 0;
    final handle = await file.open();
    try {
      if (start > 0) await handle.setPosition(start);
      final bytes = await handle.read(maxBytes);
      return LogPreview(
        content: const Utf8Decoder(allowMalformed: true).convert(bytes),
        truncated: start > 0,
      );
    } finally {
      await handle.close();
    }
  }
}
