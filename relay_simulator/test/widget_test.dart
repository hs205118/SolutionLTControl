import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
