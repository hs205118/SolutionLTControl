import '../../../data/models/raw_data_packet.dart';
import '../../../data/models/parsed_data.dart';

abstract class DataParser {
  ParsedData parse(RawDataPacket packet);
}

/// 示例实现：把 packet.bytes[1..3] 组合成一个值 / 100.0
class SimpleDataParser implements DataParser {
  @override
  ParsedData parse(RawDataPacket packet) {
    final b = packet.bytes;
    if (b.length < 5) {
      throw Exception('packet too short');
    }
    final val = (b[1] << 16) | (b[2] << 8) | b[3];
    final doubleV = val / 100.0;
    return ParsedData(
      sourceId: packet.sourceId,
      value: doubleV,
      timestamp: packet.timestamp,
    );
  }
}
