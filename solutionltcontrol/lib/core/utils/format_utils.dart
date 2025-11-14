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
}
