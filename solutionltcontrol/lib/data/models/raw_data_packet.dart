/// 原始数据包（未解析）
/// 一般是从硬件直接接收到的二进制数据
class RawDataPacket {
  final String sourceId;
  final List<int> bytes;
  final DateTime timestamp;

  RawDataPacket({
    required this.sourceId,
    required this.bytes,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}
