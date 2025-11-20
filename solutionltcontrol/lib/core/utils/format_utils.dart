class FormatUtils {
  /// 将字节列表（List<int> 或 Uint8List）转换为十六进制字符串，
  /// 每个字节之间用空格分隔。
  /// 例如：[0x1A, 0x2B, 0x3C] -> "1a 2b 3c"
  static String bytesToHexString(List<int>? bytes) {
    if (bytes == null || bytes.isEmpty) return '';
    return bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join(' ');
  }

  /// 将字节列表（List<int>）直接转换为其代表的ASCII/Latin-1字符串。
  /// 例如：[0x48, 0x65, 0x6c, 0x6c, 0x6f] -> "Hello"
  static String bytesToAsciiString(List<int>? bytes) {
    if (bytes == null || bytes.isEmpty) return '';
    // String.fromCharCodes 会将每个整数视为一个字符编码值并转换为字符串。
    // 对于0-255范围内的值，这相当于ASCII或Latin-1解码。
    return String.fromCharCodes(bytes);
  }
}
