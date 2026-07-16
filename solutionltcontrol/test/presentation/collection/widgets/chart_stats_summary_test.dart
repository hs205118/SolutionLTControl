import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/chart_stats_summary.dart';

void main() {
  testWidgets('窄屏下记录数和三个曲线统计值保持单行', (tester) async {
    tester.view.physicalSize = const Size(320, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ChartStatsSummary(
            recordCountLabel: '记录数',
            recordCount: 128,
            items: [
              ChartStatSummaryItem(
                label: '最大值',
                value: '88.8',
                icon: Icons.trending_up,
                color: Colors.red,
              ),
              ChartStatSummaryItem(
                label: '最小值',
                value: '12.3',
                icon: Icons.trending_down,
                color: Colors.blue,
              ),
              ChartStatSummaryItem(
                label: '平均值',
                value: '45.6',
                icon: Icons.show_chart,
                color: Colors.green,
              ),
            ],
          ),
        ),
      ),
    );

    final recordTop = tester.getTopLeft(find.text('记录数'));
    final maxTop = tester.getTopLeft(find.text('最大值'));
    expect(maxTop.dy, recordTop.dy);
    expect(tester.getTopLeft(find.text('最小值')).dy, maxTop.dy);
    expect(tester.getTopLeft(find.text('平均值')).dy, maxTop.dy);
    expect(find.text('128'), findsOneWidget);
    expect(find.byKey(const ValueKey('chart-record-count')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
