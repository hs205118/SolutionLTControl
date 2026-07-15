import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/data/datasources/communication/connection.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/services/data/data_pipeline_policy.dart';

void main() {
  group('dataPipelineRouteFor', () {
    test('本地看板连接优先分流，不受普通管道接收状态闸门影响', () {
      final manager = _TestCommManager()
        ..usage = CommManagerUsage.monitorBoardLocal
        ..status = CommStatus.connected
        ..recvStatus = CommDataRecvStatus.waitStart;

      expect(
        dataPipelineRouteFor(manager),
        DataPipelineRoute.monitorBoardLocal,
      );
    });

    test('普通采集按连接状态和接收状态决定是否处理', () {
      final manager = _TestCommManager()
        ..usage = CommManagerUsage.normalCollection
        ..status = CommStatus.disconnectByRemote
        ..recvStatus = CommDataRecvStatus.recving;
      expect(dataPipelineRouteFor(manager), DataPipelineRoute.disconnected);

      manager
        ..status = CommStatus.connected
        ..recvStatus = CommDataRecvStatus.stopped;
      expect(dataPipelineRouteFor(manager), DataPipelineRoute.receiveDisabled);

      manager.recvStatus = CommDataRecvStatus.recving;
      expect(dataPipelineRouteFor(manager), DataPipelineRoute.process);
    });
  });

  test('相同连接和原因只报告一次，恢复后允许再次报告', () {
    final deduplicator = DropReasonDeduplicator();

    expect(deduplicator.shouldReport('conn-1', 'receive_waitStart'), isTrue);
    expect(deduplicator.shouldReport('conn-1', 'receive_waitStart'), isFalse);
    expect(deduplicator.shouldReport('conn-1', 'receive_stopped'), isTrue);
    expect(deduplicator.shouldReport('conn-2', 'receive_stopped'), isTrue);

    deduplicator.clear('conn-1');
    expect(deduplicator.shouldReport('conn-1', 'receive_stopped'), isTrue);
  });
}

class _TestCommManager extends ICommManager with CommStatusMixin {
  @override
  Future<void> disconnect() async {}

  @override
  String? getDeviceName() => '测试设备';

  @override
  String getDeviceId() => 'device-1';

  @override
  DeviceType getDeviceType() => DeviceType.bluetoothClient;

  @override
  String getShowName() => '测试设备';

  @override
  Future<void> init(Map<String, dynamic> config) async {}

  @override
  Future<bool> isConnected() async => status == CommStatus.connected;

  @override
  Stream<Connection> onNewConnection() => const Stream.empty();

  @override
  Future<bool> pauseReceivingData() async => true;

  @override
  Future<bool> restart() async => true;

  @override
  Future<bool> resumeReceivingData() async => true;

  @override
  Future<bool> start() async => true;

  @override
  Future<bool> startReceivingData() async => true;
}
