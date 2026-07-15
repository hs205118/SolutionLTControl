import 'dart:async';

import 'package:solutionltcontrol/core/utils/log.dart';

import '../../config/download_config_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import '../communication/parsers/protocol_parser.dart';
import '../data/data_processor.dart';
import '../../../data/repositories/settings_config.dart';

/// 修改时间：2026-07-14  修改原因：增加手机端/电脑端共用采集主链路阅读导航。
///
/// 主路径：平台通信数据源 -> GenericCommManager -> MultiCommManager -> 本类 ->
/// SimpleProtocolParser -> SimpleDataProcessor -> DatabaseDataStorage -> 客户端 SQLite。
/// monitorBoardLocal 是例外：它在这里主动返回，由 LocalConnectionTab 使用同一解析器
/// 单独完成“显示、报告归属、本地 SQLite、服务器同步”，避免一份数据写入两套业务表。
class DataPipeline {
  final MultiCommManager multiManager;
  final ProtocolParser protocolParser;
  final SimpleDataProcessor processor;
  final DownloadConfigProvider configProvider;
  DataPipeline({
    required this.multiManager,
    required this.protocolParser,
    required this.processor,
    required this.configProvider,
  });

  void dispose() {}

  Future<void> start({Map<String, dynamic> config = const {}}) async {
    await multiManager.initAll(config);
    await multiManager.startAll();

    // 修改时间：2026-07-14  修改原因：说明解析前的状态闸门与数据分流。
    // 监听来自所有连接的统一原始字节流。先用 connectionId 找回 manager，检查连接和
    // 接收状态，再按 usage 分流；被暂停的数据会在解析前丢弃，因而不会进入本地 SQLite。
    multiManager.connectionDataStream.listen((cd) {
      var vCurMgr = multiManager.getManagerByConnectionId(cd.connectionId);
      if (vCurMgr == null) {
        Log.i("[DataPipeline] 没有管理对象，丢弃数据包: connectionId=${cd.connectionId}");
        return;
      }
      final isInspection = vCurMgr.usage == CommManagerUsage.inspection;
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

      switch (vCurMgr.usage) {
        case CommManagerUsage.monitorBoardLocal:
          // 本地采集页自己订阅同一 connectionDataStream。这里返回可避免普通采集表与
          // MonitorBoardLocalRelayPacket 表同时保存同一物理数据包。
          return;
        case CommManagerUsage.liteCollection:
          cd.rawDataCollectionRecordId =
              vCurMgr.activeRawDataCollectionRecordId ?? cd.connectionId;
          vCurMgr.setLastConnectionData(cd);
          processor.processRawData(cd);
          return;
        case CommManagerUsage.normalCollection:
        case CommManagerUsage.inspection:
          // 协议解析：任意长度 bytes 分片 -> 0..n 个 ParsedData。解析器内部按连接缓存
          // 半包，并完成帧头、长度标识、校验和、设备码、单位码和数值转换。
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
              // 处理层会更新页面内存统计，并通过 DatabaseDataStorage 将记录头和测量点
              // 写入手机/电脑本地 SQLite；服务器同步属于后续独立同步流程。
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
