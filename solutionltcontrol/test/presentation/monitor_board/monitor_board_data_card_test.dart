import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import 'package:solutionltcontrol/presentation/monitor_board/widgets/monitor_board_data_card.dart';

void main() {
  testWidgets('本地曲线放大页统计布局一致且新会话不保留旧曲线', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final language = DownloadLanguageProvider()
      ..currentLanguageData = {
        'table.stat.max': '最大值',
        'table.stat.min': '最小值',
        'table.stat.avg': '平均值',
        'table.stat.total_records': '记录数',
        'device_card.view_chart': '查看历史曲线',
        'device_card.collapse_chart': '收起历史曲线',
        'chart.fullscreen': '放大曲线',
        'chart.latest': '最近',
        'table.records': '条',
        'chart.gesture_hint': '缩放提示',
        'chart.reset': '重置',
        'table.history': '历史记录',
        'table.header.time': '时间',
        'table.header.value': '数值',
        'table.header.unit': '单位',
        'table.header.material': '材料',
        'chart_detail.realtime_value': '实时值',
        'chart_detail.updated_at': '更新时间',
        'device_monitor.no_data': '暂无数据',
      };
    final oldData = [
      _data(10, DateTime(2026, 7, 15, 10), '10.0'),
      _data(20, DateTime(2026, 7, 15, 10, 1), '20.0'),
    ];

    Widget app(List<ParsedData> data) => MultiProvider(
          providers: [
            ChangeNotifierProvider<DownloadLanguageProvider>.value(
              value: language,
            ),
            ChangeNotifierProvider(create: (_) => ConfigStorageProvider()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: MonitorBoardDataCard(
                  key: const ValueKey('local-card'),
                  id: 'local-test',
                  title: '本地设备',
                  online: false,
                  data: data,
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(app(oldData));
    await tester.tap(find.text('查看历史曲线'));
    await tester.pump(const Duration(milliseconds: 300));
    final fullscreenButton = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('放大曲线'),
        matching: find.byType(IconButton),
      ),
    );
    fullscreenButton.onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AppBar), findsOneWidget);

    // 记录数位于最前面，与三个统计值横向排成一行。
    expect(tester.getTopLeft(find.text('记录数')).dy,
        tester.getTopLeft(find.text('最大值')).dy);
    expect(tester.getTopLeft(find.text('最大值')).dy,
        tester.getTopLeft(find.text('最小值')).dy);
    expect(tester.getTopLeft(find.text('最大值')).dy,
        tester.getTopLeft(find.text('平均值')).dy);
    expect(find.byIcon(Icons.trending_up), findsOneWidget);
    expect(find.byIcon(Icons.trending_down), findsOneWidget);
    expect(find.byIcon(Icons.show_chart), findsOneWidget);
    expect(find.byKey(const ValueKey('chart-record-count')), findsOneWidget);

    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(app(const []));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('10.0'), findsNothing);
    expect(find.text('20.0'), findsNothing);
    expect(find.text('暂无数据'), findsOneWidget);
  });
}

ParsedData _data(double value, DateTime timestamp, String text) {
  final data = ParsedData(
    deviceId: 'device',
    connectionId: 'connection',
    mtypeCode: 3,
    dtypeCode: 25,
    dValue: value,
    strValue: text,
    nDecimalPlaces: 1,
    timestamp: timestamp,
  );
  data.deviceName = '本地设备';
  data.unitName = 'mm';
  data.material = '钢板';
  return data;
}
