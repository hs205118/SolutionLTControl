import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/presentation/inspection/widgets/inspection_history_table.dart';

void main() {
  testWidgets('测试点标题直接控制数据表格展开且不显示历史记录二级标题', (tester) async {
    final language = DownloadLanguageProvider()
      ..currentLanguageData = {
        'table.records': '条',
        'table.header.time': '时间',
        'table.header.value': '数值',
        'table.header.unit': '单位',
        'table.header.material': '材料',
        'table.history': '历史记录',
      };

    // 修改时间：2026-07-12  修改原因：覆盖本次单层折叠需求，确保灰色标题
    // 直接显示测试点和设备名称，点击标题才展示数据列，且不再渲染“历史记录”层。
    await tester.pumpWidget(
      ChangeNotifierProvider<DownloadLanguageProvider>.value(
        value: language,
        child: const MaterialApp(
          home: Scaffold(
            body: InspectionHistoryTable(
              pointName: '测试点 A',
              deviceName: '测厚仪',
              rows: [
                InspectionHistoryRow(
                  id: 'packet-1',
                  timestamp: null,
                  value: '12.30',
                ),
              ],
              unit: 'mm',
              material: '钢板',
            ),
          ),
        ),
      ),
    );

    expect(find.text('测试点 A'), findsOneWidget);
    expect(find.text('测厚仪'), findsOneWidget);
    expect(find.text('历史记录'), findsNothing);
    expect(find.text('12.30'), findsNothing);

    await tester.tap(find.text('测试点 A'));
    await tester.pump();

    expect(find.text('时间'), findsOneWidget);
    expect(find.text('12.30'), findsOneWidget);
    expect(find.text('mm'), findsOneWidget);
    expect(find.text('钢板'), findsOneWidget);
    expect(find.text('历史记录'), findsNothing);
  });
}
