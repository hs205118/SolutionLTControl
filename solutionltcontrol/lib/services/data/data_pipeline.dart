import '../communication/communication_manager.dart';
import '../communication/parsers/protocol_parser.dart';
import 'data_processor.dart';
import '../communication/communication_type.dart';

class DataPipeline {
  final CommunicationManager commManager;
  final ProtocolParser parser;
  final BaseDataProcessor processor;

  DataPipeline({
    required this.commManager,
    required this.parser,
    required this.processor,
  });

  void start() {
    // 先初始化通信层
    commManager.init(CommunicationType.mock);
    commManager.connect({'host': '127.0.0.1', 'port': 8888});

    commManager.parsedDataStream.listen((parsed) {
      processor.process(parsed);
      print(parsed);
    });
  }
}
