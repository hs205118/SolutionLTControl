import 'dart:math';
import '../../../data/models/parsed_data.dart';

/// 抽象协议解析器
abstract class ProtocolParser {
  /// 接收 bytes，返回 0..n 个 RawDataPacket（每个包内已经带 sourceId）
  List<ParsedData> parseBytes(List<int> bytes,
      {required String connectionId, required String deviceId});
}

/// 示例简单解析器：包格式 [0xAA, b1, b2, b3, 0x55]
///
/// 修改时间：2026-07-14  修改原因：按实际 LT 11 字节协议补充解析说明，不修改算法。
/// 实际帧为：0x10、0x08、设备码、单位/功能码、5 个数值位、小数/符号标志、校验和。
/// 蓝牙和串口回调都可能产生半包或粘包，所以 [_buffers] 必须按 connectionId 保存
/// 未消费字节；每找到一帧就输出 ParsedData，剩余半帧留给下一次 parseBytes 调用。
class SimpleProtocolParser implements ProtocolParser {
  final Map<String, List<int>> _buffers = {};

  @override
  List<ParsedData> parseBytes(List<int> bytes,
      {required String connectionId, required String deviceId}) {
    // 每条物理连接独立缓冲，防止手机/电脑同时连接多个仪器时相互串包。
    _buffers.putIfAbsent(connectionId, () => []);
    final buf = _buffers[connectionId]!;
    buf.addAll(bytes);

    final List<ParsedData> out = [];

    // 每个完整包长度 = 1 (0x10) + 1 (0x08) + 8 (数据) + 1 (校验) = 11
    const packetLength = 11;

    while (buf.length >= packetLength) {
      // 帧头不匹配时只丢 1 字节并继续扫描，这既能跳过噪声，也能保留后续合法帧。
      if (buf[0] != 0x10) {
        buf.removeAt(0);
        continue;
      }

      // step2: 检查长度标识
      if (buf[1] != 0x08) {
        buf.removeAt(0);
        continue;
      }

      // step4: 拿到一个完整包
      final packet = buf.sublist(0, packetLength);

      // 校验覆盖索引 1..9，不包含 0x10 帧头和末尾校验字节；服务端解析器采用同一规则。
      int calcChecksum = 0;
      // 从索引 1 开始，到最后一个元素（不包括末尾的校验位）
      for (int i = 1; i < packet.length - 1; i++) {
        calcChecksum = (calcChecksum + packet[i]) & 0xFF; // 每步都截断到 byte
      }
      final rawChecksum = packet.last;

      if (calcChecksum != rawChecksum) {
        // 校验和不对，丢弃一个字节继续
        buf.removeAt(0);
        continue;
      }

      // step6: 解包数据
      final mtype = packet[2];
      final dtype = packet[3];
      final decimalAndSign = packet[9];

      // step7: byte[9] 的 0..4 表示正数小数位，5..9 表示负数小数位。
      if (!(decimalAndSign >= 0 && decimalAndSign <= 9)) {
        // 校验和对了但小数点非法，丢弃整个包
        buf.removeRange(0, packetLength);
        continue;
      }

      // 5 个数值位按十进制位权还原；协议中的 0x0A 表示空位，本项目按 0 处理。
      int nValue = getByteValue(packet[4]) * 10000 +
          getByteValue(packet[5]) * 1000 +
          getByteValue(packet[6]) * 100 +
          getByteValue(packet[7]) * 10 +
          getByteValue(packet[8]) * 1;
      final isNegative = decimalAndSign >= 5;
      final decimal = decimalAndSign % 5;

      double dTempValue = pow(10, decimal).toDouble();
      dTempValue = nValue / dTempValue;
      if (isNegative) dTempValue = -dTempValue;
      String strTempValue = dTempValue.toStringAsFixed(decimal);
      // step8: 构造 ParsedData
      //解析的这个数据包，定义这个数据包对应值以及对应哪个连接
      var curParsedPacket = ParsedData(
        deviceId: deviceId,
        connectionId: connectionId,
        mtypeCode: mtype,
        dtypeCode: dtype,
        dValue: dTempValue,
        strValue: strTempValue,
        nDecimalPlaces: decimal,
        timestamp: DateTime.now(),
      );
      out.add(curParsedPacket);

      // step9: 从 buffer 删除已处理数据
      buf.removeRange(0, packetLength);
    }

    return out;
  }

  int getByteValue(int curByte) {
    if (curByte == 0x0A) {
      return 0;
    }
    return curByte;
  }
}
