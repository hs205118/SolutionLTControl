import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/services/export/report_excel_export_service.dart';

void main() {
  test('按单位拆分 sheet 并输出统一 UTF-8 中文标题', () async {
    final bytes = await ReportExcelExportService.build([
      ReportExcelRow(
        unitCode: 16,
        device: '透光率仪',
        generatedAt: DateTime(2026, 7, 10, 9, 8, 7),
        value: '88.6 % 玻璃',
        material: '玻璃',
        unit: '%',
      ),
      ReportExcelRow(
        unitCode: 17,
        device: '厚度仪',
        generatedAt: DateTime(2026, 7, 10, 9, 8, 8),
        value: '2.5',
        material: '钢板',
        unit: 'mm',
      ),
    ]);

    final workbook = Excel.decodeBytes(bytes);
    expect(workbook.sheets.keys,
        containsAll(['1_16_20260710090807', '2_17_20260710090808']));
    final first = workbook.sheets['1_16_20260710090807']!;
    expect(
      first.rows.first.map((cell) => cell?.value.toString()).toList(),
      ReportExcelExportService.headers,
    );
    expect(first.rows[1][1]?.value.toString(), '透光率仪');
    expect(first.rows[1][3]?.value.toString(), '88.6');
    expect(first.rows[1][4]?.value.toString(), '玻璃');
    expect(first.rows[1][5]?.value.toString(), '%');
  });
}
