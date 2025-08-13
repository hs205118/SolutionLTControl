import '../../../data/models/raw_data_packet.dart';

/// 协议解析器：负责从原始字节流中拆出完整数据包
abstract class ProtocolParser {
  /// 输入原始字节流，返回零个或多个完整数据包
  List<RawDataPacket> parseBytes(List<int> input);
}

/// 一个示例协议解析器：
/// 数据包格式: [0xAA, val1, val2, val3, 0x55]
class SimpleProtocolParser implements ProtocolParser {
  final List<int> _buffer = [];

  @override
  List<RawDataPacket> parseBytes(List<int> input) {
    _buffer.addAll(input);
    List<RawDataPacket> packets = [];

    while (_buffer.length >= 5) {
      // 找到头字节
      if (_buffer[0] != 0xAA) {
        _buffer.removeAt(0);
        continue;
      }
      // 检查是否有完整包
      if (_buffer.length >= 5 && _buffer[4] == 0x55) {
        final packetBytes = _buffer.sublist(0, 5);
        packets.add(RawDataPacket(packetBytes));
        _buffer.removeRange(0, 5);
      } else {
        // 没有完整包，等待更多数据
        break;
      }
    }

    return packets;
  }
}
