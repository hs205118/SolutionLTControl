import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';

import '../../config/download_config_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import '../communication/parsers/protocol_parser.dart';
import '../data/data_processor.dart';
import '../../../data/repositories/settings_config.dart';

class DataPipeline {
  final MultiCommManager multiManager;
  final ProtocolParser protocolParser;
  final SimpleDataProcessor processor;
  final DownloadConfigProvider configProvider;
  final UserConfigProvider userConfigProvider;
  final Map<String, String> _lastPacketSignatureByConnectionId = {};

  DataPipeline({
    required this.multiManager,
    required this.protocolParser,
    required this.processor,
    required this.configProvider,
    required this.userConfigProvider,
  });

  void dispose() {}

  void _trackPacketSwitch(
    ParsedData packet,
    DeviceConfig device,
    UnitConfig unit,
  ) {
    final currentSignature = '${packet.mtypeCode}:${packet.dtypeCode}';
    final previousSignature =
        _lastPacketSignatureByConnectionId[packet.connectionId];

    if (previousSignature == null) {
      Log.breadcrumb(
        '[DataPipeline] 首次识别 connection=${packet.connectionId}, '
        'deviceId=${packet.deviceId}, showName=${packet.showName}, '
        'mt=${packet.mtypeCode}, dt=${packet.dtypeCode}, '
        'device=${device.deviceName}, unit=${unit.unitName}, material=${unit.material}',
        tag: 'PIPELINE',
      );
    } else if (previousSignature != currentSignature) {
      final previous = previousSignature.split(':');
      final switchTypes = <String>[];
      if (previous.isNotEmpty && previous.first != '${packet.mtypeCode}') {
        switchTypes.add('仪器');
      }
      if (previous.length > 1 && previous[1] != '${packet.dtypeCode}') {
        switchTypes.add('单位');
      }

      final switchLabel = switchTypes.isEmpty ? '数据路由' : switchTypes.join('+');
      Log.breadcrumb(
        '[DataPipeline] 检测到$switchLabel切换 connection=${packet.connectionId}, '
        'deviceId=${packet.deviceId}, showName=${packet.showName}, '
        '$previousSignature -> $currentSignature, '
        'device=${device.deviceName}, unit=${unit.unitName}, material=${unit.material}',
        tag: 'PIPELINE',
      );
    }

    _lastPacketSignatureByConnectionId[packet.connectionId] = currentSignature;
  }

  Future<void> start({Map<String, dynamic> config = const {}}) async {
    await multiManager.initAll(config);
    await multiManager.startAll();

    // 监听来自所有 connections 的统一 ConnectionData 流
    multiManager.connectionDataStream.listen((cd) {
      var vCurMgr = multiManager.getManagerByConnectionId(cd.connectionId);
      if (vCurMgr == null) {
        debugPrint("没有管理对象直接丢弃这个数据包");
        return;
      }
      if (vCurMgr.status != CommStatus.connected) {
        //只有连接了的设备才继续处理这个数据包
        debugPrint("不是连接状态丢弃数据包");
        return;
      }
      if (vCurMgr.recvStatus != CommDataRecvStatus.recving) {
        //只有接收状态才接收这个数据包
        debugPrint("不是接收状态丢弃数据包");
        return;
      }
      cd.showName = vCurMgr.getShowName();

      if (userConfigProvider.getUseLiteMode()) {
        vCurMgr.setLastConnectionData(cd);

        // 精简模式：直接将原始 ConnectionData 交给 processor 的新通道处理
        // 注意：精简模式下不支持巡检功能，因为没有解析的设备信息
        debugPrint(
            '[DataPipeline] Lite mode - skipping parsing, inspection not supported');
        processor.processRawData(cd);
      } else {
        // 1) 协议解析：bytes -> List<RawDataPacket>
        final pkts = protocolParser.parseBytes(cd.bytes,
            connectionId: cd.connectionId, deviceId: cd.deviceId);
        for (var p in pkts) {
          //先找到设备
          var matchingDevices = configProvider
              .currentSettingsConfigData.deviceList
              .where((device) => device.deviceCode == p.mtypeCode);

          if (matchingDevices.isEmpty) {
            Log.w(
              '[DataPipeline] 未找到设备配置 connection=${p.connectionId}, '
              'deviceId=${p.deviceId}, showName=${p.showName}, mt=${p.mtypeCode}, dt=${p.dtypeCode}',
            );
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
            Log.w(
              '[DataPipeline] 未找到单位配置 connection=${p.connectionId}, '
              'deviceId=${p.deviceId}, showName=${p.showName}, '
              'mt=${p.mtypeCode}, dt=${p.dtypeCode}, device=${vDevice.deviceName}',
            );
            continue;
          }
          //根据配置进行进一步数据配置
          //settingsRepository.
          p.deviceGroupId = p.connectionId +
              //只用mttypeCode来获取这个分组
              p.mtypeCode.toString(); //+ p.dtypeCode.toString();
          p.deviceName = vDevice.deviceName;
          p.unitName = vUnit.unitName;
          p.material = vUnit.material;
          p.showName = vCurMgr.getShowName();

          _trackPacketSwitch(p, vDevice, vUnit);

          //缓存最后一次数据包方便后面拿到code等信息
          vCurMgr.setLastPacket(p);

          // 3) 处理（存储/统计/缓存）
          processor.process(p);
        }
      }
    });
  }

  Future<void> stop() async {
    await multiManager.stopAll();
  }
}
