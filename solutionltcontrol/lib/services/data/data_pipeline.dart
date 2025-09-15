import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../communication/multi_comm_manager.dart';
import '../communication/parsers/protocol_parser.dart';
import '../data/data_processor.dart';
import '../../../data/repositories/settings_config.dart';
import '../../../data/repositories/settings_repository_impl.dart';

class DataPipeline {
  final MultiCommManager multiManager;
  final ProtocolParser protocolParser;
  final SimpleDataProcessor processor;
  final SettingsRepositoryImpl settingsRepository;
  SettingsConfig? latestConfig;

  DataPipeline({
    required this.multiManager,
    required this.protocolParser,
    required this.processor,
    required this.settingsRepository,
  }) {
    // 🔑 用 ChangeNotifier 监听配置变化
    settingsRepository.addListener(_onConfigChanged);

    // 初始化读取一次
    settingsRepository.loadConfig().then((c) {
      latestConfig = c;
    });
  }

  void _onConfigChanged() {
    latestConfig = settingsRepository.currentConfig;
  }

  void dispose() {
    // ⚠️ 记得释放监听
    settingsRepository.removeListener(_onConfigChanged);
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
        //先找到设备
        var matchingDevices =
            latestConfig?.deviceList.where(
              (device) => device.deviceCode == p.mtypeCode,
            ) ??
            [];

        if (matchingDevices.isEmpty) {
          print("未找到设备: ${p.mtypeCode}");
          // 未找到设备，跳过
          continue;
        }

        DeviceConfig vDevice = matchingDevices.first;
        //继续找到单位
        var vUnits = vDevice.listUnit
            .where((unit) => unit.unitCode == p.dtypeCode)
            .toList();

        var vUnit = vUnits.isNotEmpty ? vUnits.first : null;
        if (vUnit == null) {
          // 未找到单位，跳过
          print(
            "未找到单位: ${p.mtypeCode} - ${p.dtypeCode} in device ${vDevice.deviceName}",
          );
          continue;
        }
        //根据配置进行进一步数据配置
        //settingsRepository.
        p.deviceGroupId =
            p.connectionId + p.mtypeCode.toString() + p.dtypeCode.toString();
        p.deviceName = vDevice.deviceName;
        p.unitName = vUnit.unitName;
        p.material = vUnit.material;

        // 3) 处理（存储/统计/缓存）
        processor.process(p);
      }
    });
  }

  Future<void> stop() async {
    await multiManager.stopAll();
  }
}
