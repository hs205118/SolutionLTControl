import '../../../data/models/raw_data_packet.dart';

/// 抽象协议解析器
abstract class ProtocolParser {
  /// 接收 bytes，返回 0..n 个 RawDataPacket（每个包内已经带 sourceId）
  List<RawDataPacket> parseBytes(List<int> bytes, {required String sourceId});
}

/// 示例简单解析器：包格式 [0xAA, b1, b2, b3, 0x55]
class SimpleProtocolParser implements ProtocolParser {
  final Map<String, List<int>> _buffers = {};

  @override
  List<RawDataPacket> parseBytes(List<int> bytes, {required String sourceId}) {
    print("xxxx:");
    print(bytes.length);

    _buffers.putIfAbsent(sourceId, () => []);
    final buf = _buffers[sourceId]!;
    buf.addAll(bytes);

    final List<RawDataPacket> out = [];
    while (buf.length >= 5) {
      if (buf[0] != 0xAA) {
        buf.removeAt(0);
        continue;
      }
      if (buf.length < 5) break;
      if (buf[4] == 0x55) {
        final packet = buf.sublist(0, 5);
        out.add(RawDataPacket(sourceId: sourceId, bytes: packet));
        buf.removeRange(0, 5);
      } else {
        // header ok but no tail yet
        break;
      }
    }
    return out;
  }
}
