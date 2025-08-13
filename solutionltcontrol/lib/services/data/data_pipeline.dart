import '../communication/multi_comm_manager.dart';
import '../communication/parsers/protocol_parser.dart';
import '../communication/parsers/data_parser.dart';
import '../data/data_processor.dart';

class DataPipeline {
  final MultiCommManager multiManager;
  final ProtocolParser protocolParser;
  final DataParser dataParser;
  final SimpleDataProcessor processor;

  DataPipeline({
    required this.multiManager,
    required this.protocolParser,
    required this.dataParser,
    required this.processor,
  });

  Future<void> start({Map<String, dynamic> config = const {}}) async {
    await multiManager.initAll(config);
    await multiManager.startAll();

    // 监听来自所有 connections 的统一 ConnectionData 流
    multiManager.connectionDataStream.listen((cd) {
      // 1) 协议解析：bytes -> List<RawDataPacket>
      final pkts = protocolParser.parseBytes(cd.bytes, sourceId: cd.sourceId);
      for (var p in pkts) {
        // 2) 数据解析：RawDataPacket -> ParsedData
        final parsed = dataParser.parse(p);
        // 3) 处理（存储/统计/缓存）
        processor.process(parsed);
      }
    });
  }

  Future<void> stop() async {
    await multiManager.stopAll();
  }
}
