import 'dart:async';
import '../../data/datasources/communication/base_communication_datasource.dart';
import '../../data/models/parsed_data.dart';
import '../../data/models/raw_data_packet.dart';
import 'communication_factory.dart';
import 'communication_type.dart';
import 'parsers/protocol_parser.dart';
import 'parsers/data_parser.dart';

class CommunicationManager {
  BaseCommunicationDataSource? _dataSource;
  StreamSubscription<List<int>>? _subscription;
  final _controller = StreamController<ParsedData>.broadcast();

  late ProtocolParser _protocolParser;
  late DataParser _dataParser;

  Stream<ParsedData> get parsedDataStream => _controller.stream;

  void init(
    CommunicationType type, {
    ProtocolParser? protocolParser,
    DataParser? dataParser,
  }) {
    _dataSource = CommunicationFactory.create(type);
    _protocolParser = protocolParser ?? SimpleProtocolParser();
    _dataParser = dataParser ?? SimpleDataParser();
  }

  Future<bool> connect(Map<String, dynamic> config) async {
    if (_dataSource == null) throw Exception("未初始化通信方式");
    bool result = await _dataSource!.connect(config);
    if (result) {
      _subscription = _dataSource!.dataStream.listen((bytes) {
        // 协议解析：字节流 -> RawDataPacket
        final rawPackets = _protocolParser.parseBytes(bytes);
        for (var packet in rawPackets) {
          // 数据解析：RawDataPacket -> ParsedData
          final parsed = _dataParser.parse(packet);
          _controller.add(parsed);
        }
      });
    }
    return result;
  }

  Future<void> disconnect() async {
    await _subscription?.cancel();
    await _dataSource?.disconnect();
  }

  bool get isConnected => _dataSource?.isConnected ?? false;

  Future<void> send(List<int> data) async {
    if (_dataSource == null) throw Exception("未初始化通信方式");
    await _dataSource!.send(data);
  }
}
