import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/connection.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/collection_shared_widgets.dart';

void main() {
  testWidgets('远端断开且检测进行中时只显示重新连接和结束', (tester) async {
    final manager = _TestCommManager()
      ..status = CommStatus.disconnectByRemote
      ..activeRawDataCollectionRecordId = 'active-record';
    var reconnectCount = 0;
    var finishCount = 0;

    await tester.pumpWidget(
      _testApp(
        CollectionDeviceActions(
          manager: manager,
          connected: false,
          receiving: true,
          hasActiveMeasurement: true,
          resumeLabel: false,
          onConnect: () => reconnectCount++,
          onFinish: () => finishCount++,
          showDisconnectedStatusIcon: true,
        ),
      ),
    );

    expect(find.byIcon(Icons.bluetooth_disabled), findsNothing);
    expect(find.text('mb.local.reconnect'), findsOneWidget);
    expect(find.text('mb.local.finish_receiving'), findsOneWidget);
    expect(find.text('mb.local.disconnect'), findsNothing);
    expect(find.text('mb.local.start_receiving'), findsNothing);
    expect(find.text('mb.local.pause_receiving'), findsNothing);

    await tester.tap(find.text('mb.local.reconnect'));
    expect(reconnectCount, 1);
    await tester.tap(find.text('mb.local.finish_receiving'));
    expect(finishCount, 1);
  });

  testWidgets('重新连接成功后显示断开、开始和结束', (tester) async {
    final manager = _TestCommManager()
      ..status = CommStatus.connected
      ..recvStatus = CommDataRecvStatus.waitStart
      ..activeRawDataCollectionRecordId = 'active-record';

    await tester.pumpWidget(
      _testApp(
        CollectionDeviceActions(
          manager: manager,
          connected: true,
          receiving: false,
          hasActiveMeasurement: true,
          resumeLabel: false,
          onConnect: () {},
          onDisconnect: () {},
          onStartOrResume: () {},
          onFinish: () {},
        ),
      ),
    );

    expect(find.text('mb.local.disconnect'), findsOneWidget);
    expect(find.text('mb.local.start_receiving'), findsOneWidget);
    expect(find.text('mb.local.finish_receiving'), findsOneWidget);
    expect(find.text('mb.local.reconnect'), findsNothing);
  });

  testWidgets('远端断开的检测结束后恢复初始未连接操作状态', (tester) async {
    await tester.pumpWidget(
      _testApp(
        CollectionDeviceActions(
          manager: null,
          connected: false,
          receiving: false,
          hasActiveMeasurement: false,
          resumeLabel: false,
          onConnect: () {},
          showDisconnectedStatusIcon: false,
        ),
      ),
    );

    expect(find.text('mb.local.connect_device'), findsOneWidget);
    expect(find.text('mb.local.finish_receiving'), findsNothing);
    expect(find.byIcon(Icons.bluetooth_disabled), findsNothing);
    expect(find.text('mb.local.disconnect'), findsNothing);
  });

  testWidgets('无进行中检测的断连 manager 不显示重新连接', (tester) async {
    final manager = _TestCommManager()
      ..status = CommStatus.disconnectByRemote
      ..recvStatus = CommDataRecvStatus.waitStart
      ..activeRawDataCollectionRecordId = null;

    await tester.pumpWidget(
      _testApp(
        CollectionDeviceActions(
          manager: manager,
          connected: false,
          receiving: false,
          hasActiveMeasurement: false,
          resumeLabel: false,
          onConnect: () {},
          showDisconnectedStatusIcon: false,
        ),
      ),
    );

    expect(find.text('mb.local.connect_device'), findsOneWidget);
    expect(find.text('mb.local.reconnect'), findsNothing);
    expect(find.text('mb.local.finish_receiving'), findsNothing);
    expect(find.byIcon(Icons.bluetooth_disabled), findsNothing);
  });
}

Widget _testApp(Widget child) {
  return ChangeNotifierProvider(
    create: (_) => DownloadLanguageProvider(),
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

class _TestCommManager extends ICommManager with CommStatusMixin {
  @override
  Future<void> disconnect() async {}

  @override
  String? getDeviceName() => '测试蓝牙';

  @override
  String getDeviceId() => '00:11:22:33:44:55';

  @override
  DeviceType getDeviceType() => DeviceType.bluetoothClient;

  @override
  String getShowName() => '测试蓝牙';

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
