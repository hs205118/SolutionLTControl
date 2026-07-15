import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relay_simulator/batch_test_tab.dart';
import 'package:relay_simulator/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('relay simulator shows persisted multi-device UI',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const RelaySimulatorApp());
    await tester.pumpAndSettle();

    expect(find.text('中转设备模拟器'), findsOneWidget);
    expect(find.text('服务器配置'), findsOneWidget);
    expect(find.text('https://meterhelper.cn'), findsOneWidget);
    expect(find.text('AIR780EP_HANSEN_001'), findsOneWidget);
    expect(find.text('硬件配置 1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(find.text('硬件配置 2'), findsOneWidget);
    expect(find.text('AIR780EP_TEST_002'), findsOneWidget);
  });

  testWidgets('batch test tab exposes account controls and test actions',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const RelaySimulatorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('批量测试'));
    await tester.pumpAndSettle();

    expect(find.text('账号与压测配置'), findsOneWidget);
    expect(find.text('服务器地址'), findsOneWidget);
    expect(find.text('中转共享密钥'), findsOneWidget);
    expect(find.text('账号或邮箱'), findsOneWidget);
    expect(find.text('密码（不会保存）'), findsOneWidget);
    expect(find.text('创建模拟设备'), findsOneWidget);
    expect(find.text('开始'), findsOneWidget);
    expect(find.text('停止'), findsOneWidget);
    expect(find.text('结束'), findsOneWidget);
    expect(find.text('导出诊断日志'), findsOneWidget);
    expect(find.text('添加硬件 ID'), findsNothing);
    final nextNumber = find.text('模拟设备（下一个编号：861234567890001）');
    final batchScroll = find
        .descendant(
          of: find.byType(BatchTestTab),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(nextNumber, 300, scrollable: batchScroll);
    expect(nextNumber, findsOneWidget);
  });

  test('batch frame and signature match the relay protocol', () {
    final generated = buildBatchFrame(Random(1));
    expect(generated.length, 11);
    expect(generated.take(4), [0x10, 0x08, 0x11, 0x12]);
    expect(generated[9], 2);
    expect(
      generated.sublist(1, 10).fold<int>(0, (sum, value) => sum + value) & 0xff,
      generated.last,
    );

    // Use the canonical 11-byte frame from the command-line simulator.
    final payload = <int>[0x10, 0x08, 1, 1, 0, 2, 6, 3, 7, 2, 0x1e];
    expect(payload.length, 11);
    expect(
      payload.sublist(1, 10).fold<int>(0, (sum, value) => sum + value) & 0xff,
      payload.last,
    );
    expect(
      signBatchPayload(
        'LTControlRelaySecret2026',
        '2026-06-11T00:00:00Z',
        payload,
      ),
      '168dbcf65309a507770368a092df38d990f93b72da562fd0af7714fd01047bb0',
    );
  });

  test('concurrency helper never exceeds its worker limit', () async {
    var active = 0;
    var maximum = 0;
    await runConcurrent(List.generate(12, (index) => index), 3, (item) async {
      active++;
      if (active > maximum) maximum = active;
      await Future<void>.delayed(const Duration(milliseconds: 2));
      active--;
    });
    expect(maximum, 3);
    expect(active, 0);
  });

  test('batch device exposes per-device comparison statistics', () {
    final device = BatchDevice(
      hardwareId: '861234567890001',
      businessDeviceId: 'relay-test',
      deviceId: 1,
      activated: true,
    )
      ..testSessionId = 99
      ..attempted = 5
      ..succeeded = 3
      ..failed = 1
      ..skipped = 1
      ..totalLatencyMs = 60
      ..maxLatencyMs = 30;

    final diagnostics = device.diagnosticsJson();
    expect(diagnostics['sessionId'], 99);
    expect(diagnostics['attempted'], 5);
    expect(diagnostics['succeeded'], 3);
    expect(diagnostics['failed'], 1);
    expect(diagnostics['skipped'], 1);
    expect(diagnostics['averageLatencyMs'], 15);
    expect(diagnostics['maxLatencyMs'], 30);
  });
}
