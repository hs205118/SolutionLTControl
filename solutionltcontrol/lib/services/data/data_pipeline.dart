import 'dart:async';

import 'package:solutionltcontrol/core/utils/log.dart';

import '../../config/download_config_provider.dart';
import '../../data/datasources/communication/connection.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../../data/datasources/communication/i_comm_manager.dart';
import '../communication/parsers/protocol_parser.dart';
import '../data/data_processor.dart';
import '../../../data/repositories/settings_config.dart';
import 'data_pipeline_policy.dart';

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
  StreamSubscription<ConnectionData>? _dataSubscription;
  final DropReasonDeduplicator _dropReasonDeduplicator =
      DropReasonDeduplicator();
  DataPipeline({
    required this.multiManager,
    required this.protocolParser,
    required this.processor,
    required this.configProvider,
  });

  void dispose() {
    unawaited(_dataSubscription?.cancel());
    _dataSubscription = null;
    _dropReasonDeduplicator.clearAll();
  }

  Future<void> start({Map<String, dynamic> config = const {}}) async {
    await multiManager.initAll(config);
    await multiManager.startAll();

    // 修改时间：2026-07-14  修改原因：说明解析前的状态闸门与数据分流。
    // 监听来自所有连接的统一原始字节流。先用 connectionId 找回 manager，并优先分流
    // monitorBoardLocal；其余用途再检查连接和接收状态。被暂停的数据会在解析前丢弃，
    // 因而不会进入普通采集的本地 SQLite。
    await _dataSubscription?.cancel();
    _dataSubscription = multiManager.connectionDataStream.listen((cd) {
      var vCurMgr = multiManager.getManagerByConnectionId(cd.connectionId);
      if (vCurMgr == null) {
        _logDroppedPacket(
          cd,
          reason: 'manager_missing',
          message: '没有管理对象',
        );
        return;
      }
      final route = dataPipelineRouteFor(vCurMgr);
      // 数据看板本地连接有独立的数据入口。必须在普通管道的状态闸门前分流，
      // 否则会记录“DataPipeline 丢弃”这种误导性日志，而本地页实际上仍可能处理该包。
      if (route == DataPipelineRoute.monitorBoardLocal) {
        _dropReasonDeduplicator.clear(cd.connectionId);
        return;
      }
      final isInspection = vCurMgr.usage == CommManagerUsage.inspection;
      if (route == DataPipelineRoute.disconnected) {
        //只有连接了的设备才继续处理这个数据包
        _logDroppedPacket(
          cd,
          manager: vCurMgr,
          reason: 'connection_${vCurMgr.status.name}',
          message: '连接未就绪',
        );
        return;
      }
      if (route == DataPipelineRoute.receiveDisabled) {
        //只有接收状态才接收这个数据包
        _logDroppedPacket(
          cd,
          manager: vCurMgr,
          reason: 'receive_${vCurMgr.recvStatus.name}',
          message: '接收状态未开启',
        );
        return;
      }
      _dropReasonDeduplicator.clear(cd.connectionId);
      cd.showName = vCurMgr.getShowName();

      switch (vCurMgr.usage) {
        case CommManagerUsage.monitorBoardLocal:
          // 已在状态闸门前分流；保留分支满足穷尽枚举检查。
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

  void _logDroppedPacket(
    ConnectionData data, {
    ICommManager? manager,
    required String reason,
    required String message,
  }) {
    // 同一连接、同一原因只记录一次，状态恢复后允许再次记录，避免设备持续上报时
    // 每包写盘造成日志风暴和界面卡顿。
    if (!_dropReasonDeduplicator.shouldReport(data.connectionId, reason)) {
      return;
    }
    Log.i(
      '[DataPipeline] $message，丢弃数据包: '
      'deviceId=${data.deviceId}, connectionId=${data.connectionId}, '
      'usage=${manager?.usage.name ?? 'unknown'}, '
      'status=${manager?.status.name ?? 'unknown'}, '
      'recvStatus=${manager?.recvStatus.name ?? 'unknown'}, reason=$reason',
    );
  }

  Future<void> stop() async {
    await multiManager.stopAll();
  }
}
