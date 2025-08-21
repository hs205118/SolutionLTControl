import '../communication/multi_comm_manager.dart';
import '../communication/parsers/protocol_parser.dart';
import '../data/data_processor.dart';
import '../../../data/repositories/settings_config.dart';
import '../../../data/repositories/settings_repository_impl.dart';

class DataPipeline {
  final MultiCommManager multiManager;
  final ProtocolParser protocolParser;
  final SimpleDataProcessor processor;
  final SettingsRepository settingsRepository;
  SettingsConfig? _latestConfig;

  DataPipeline({
    required this.multiManager,
    required this.protocolParser,
    required this.processor,
    required this.settingsRepository,
  }) {
    // 🔑 订阅配置变化
    settingsRepository.watchConfig().listen((config) {
      _latestConfig = config;
    });

    // 初始化读取一次
    settingsRepository.loadConfig().then((c) => _latestConfig = c);
  }

  Future<void> start({Map<String, dynamic> config = const {}}) async {
    await multiManager.initAll(config);
    await multiManager.startAll();

    // 监听来自所有 connections 的统一 ConnectionData 流
    multiManager.connectionDataStream.listen((cd) {
      // 1) 协议解析：bytes -> List<RawDataPacket>
      final pkts = protocolParser.parseBytes(
        cd.bytes,
        connectionId: cd.connectionId,
      );
      for (var p in pkts) {
        //根据配置进行进一步数据配置
        //settingsRepository.
        p.deviceGroupId =
            p.connectionId + p.mtypeCode.toString() + p.dtypeCode.toString();
        p.deviceName = "DeviceName";
        p.unitName = "kg";
        p.material = "物料";

        // 3) 处理（存储/统计/缓存）
        processor.process(p);
      }
    });
  }

  Future<void> stop() async {
    await multiManager.stopAll();
  }
}
