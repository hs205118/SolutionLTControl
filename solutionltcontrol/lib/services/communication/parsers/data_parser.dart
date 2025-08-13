import '../../../data/models/raw_data_packet.dart';
import '../../../data/models/parsed_data.dart';

/// 数据解析器：将 RawDataPacket 转换成 ParsedData
abstract class DataParser {
  ParsedData parse(RawDataPacket packet);
}

/// 示例数据解析器：
/// 假设数据包中 [val1, val2, val3] 组合成一个整数（大端）
class SimpleDataParser implements DataParser {
  @override
  ParsedData parse(RawDataPacket packet) {
    if (packet.bytes.length < 5) {
      throw Exception("数据包长度不足");
    }

    final val1 = packet.bytes[1];
    final val2 = packet.bytes[2];
    final val3 = packet.bytes[3];

    // 合成一个整数（大端）
    int rawValue = (val1 << 16) | (val2 << 8) | val3;

    // 假设需要转成 double
    double sensorValue = rawValue / 100.0;

    return ParsedData(value: sensorValue, timestamp: packet.timestamp);
  }
}
