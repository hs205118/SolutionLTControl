import 'dart:async';

import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';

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
  DataPipeline({
    required this.multiManager,
    required this.protocolParser,
    required this.processor,
    required this.configProvider,
    required this.userConfigProvider,
  });

  void dispose() {}

  Future<void> start({Map<String, dynamic> config = const {}}) async {
    await multiManager.initAll(config);
    await multiManager.startAll();

    // 监听来自所有 connections 的统一 ConnectionData 流
    multiManager.connectionDataStream.listen((cd) {
      var vCurMgr = multiManager.getManagerByConnectionId(cd.connectionId);
      if (vCurMgr == null) {
        Log.i("[DataPipeline] 没有管理对象，丢弃数据包: connectionId=${cd.connectionId}");
        return;
      }
      final isInspection = vCurMgr.usage == CommManagerUsage.inspection;
      if (vCurMgr.usage != CommManagerUsage.normalCollection && !isInspection) {
        Log.i("[DataPipeline] 非普通采集/巡检用途，交由专用页面处理: usage=${vCurMgr.usage}");
        return;
      }
      if (vCurMgr.status != CommStatus.connected) {
        //只有连接了的设备才继续处理这个数据包
        Log.i("[DataPipeline] 连接未就绪，丢弃数据包: status=${vCurMgr.status}");
        return;
      }
      if (vCurMgr.recvStatus != CommDataRecvStatus.recving) {
        //只有接收状态才接收这个数据包
        Log.i("[DataPipeline] 接收状态未开启，丢弃数据包: recvStatus=${vCurMgr.recvStatus}");
        return;
      }
      cd.showName = vCurMgr.getShowName();

      if (userConfigProvider.getUseLiteMode()) {
        cd.rawDataCollectionRecordId =
            vCurMgr.activeRawDataCollectionRecordId ?? cd.connectionId;
        vCurMgr.setLastConnectionData(cd);

        // 精简模式：直接将原始 ConnectionData 交给 processor 的新通道处理
        // 注意：精简模式下不支持巡检功能，因为没有解析的设备信息
        Log.i(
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
            Log.i("[DataPipeline] 未找到设备: ${p.mtypeCode}");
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
            Log.i(
              "未找到单位: ${p.mtypeCode} - ${p.dtypeCode} in device ${vDevice.deviceName}",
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

          //缓存最后一次数据包方便后面拿到code等信息
          vCurMgr.setLastPacket(p);
          unawaited(processor.configStorageProvider.recordObservedDevice(
            deviceCode: p.mtypeCode,
            deviceName: p.deviceName,
            unitCode: p.dtypeCode,
            unitName: p.unitName,
            source: isInspection ? 'inspection' : 'normalCollection',
          ));

          if (isInspection) {
            processor.addData2Inspection(p);
          } else {
            // 3) 处理（存储/统计/缓存）
            processor.process(p);
          }
        }
      }
    });
  }

  Future<void> stop() async {
    await multiManager.stopAll();
  }
}
