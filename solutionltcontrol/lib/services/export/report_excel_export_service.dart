import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';

/// 所有已保存/分享测量报告统一使用的 Excel 行结构。
class ReportExcelRow {
  final int unitCode;
  final String device;
  final DateTime? generatedAt;
  final String value;
  final String material;
  final String unit;

  const ReportExcelRow({
    required this.unitCode,
    required this.device,
    required this.generatedAt,
    required this.value,
    required this.material,
    required this.unit,
  });

  Map<String, Object?> toMap() => {
        'unitCode': unitCode,
        'device': device,
        'generatedAt': generatedAt?.toIso8601String(),
        'value': value,
        'material': material,
        'unit': unit,
      };
}

class ReportExcelExportService {
  static const headers = ['序号', '设备', '生成时间', '值', '材料', '单位'];

  /// Excel 编码属于 CPU 密集操作，放入后台 isolate，避免大量数据时界面卡死。
  static Future<Uint8List> build(List<ReportExcelRow> rows) {
    return compute(_buildWorkbook, rows.map((row) => row.toMap()).toList());
  }
}

Uint8List _buildWorkbook(List<Map<String, Object?>> rows) {
  final excel = Excel.createExcel();
  final grouped = <int, List<Map<String, Object?>>>{};
  for (final row in rows) {
    final code = row['unitCode'] as int? ?? 0;
    grouped.putIfAbsent(code, () => []).add(row);
  }

  var sheetIndex = 1;
  for (final entry in grouped.entries) {
    final firstTime = DateTime.tryParse(
          entry.value.first['generatedAt']?.toString() ?? '',
        ) ??
        DateTime.now();
    final sheetName = _sheetName(sheetIndex, entry.key, firstTime);
    final sheet = excel[sheetName];
    sheet.appendRow(ReportExcelExportService.headers
        .map<CellValue>(TextCellValue.new)
        .toList());

    var rowIndex = 1;
    for (final row in entry.value) {
      final time = DateTime.tryParse(row['generatedAt']?.toString() ?? '');
      final value = row['value']?.toString() ?? '';
      final material = row['material']?.toString() ?? '';
      final unit = row['unit']?.toString() ?? '';
      sheet.appendRow([
        IntCellValue(rowIndex++),
        TextCellValue(row['device']?.toString() ?? ''),
        TextCellValue(time == null ? '' : _displayTime(time)),
        // 修改时间：2026-07-11  修改原因：值、材料、单位已有独立列，
        // D 列只导出数值，兼容历史数据中 ShowValue 已拼接单位和材料的情况。
        TextCellValue(_measurementValueOnly(value, material, unit)),
        TextCellValue(material),
        TextCellValue(unit),
      ]);
    }
    sheetIndex++;
  }

  // 即使没有明细，也输出一个带标准标题行的工作表。
  if (grouped.isEmpty) {
    final sheet = excel[_sheetName(1, 0, DateTime.now())];
    sheet.appendRow(ReportExcelExportService.headers
        .map<CellValue>(TextCellValue.new)
        .toList());
  }
  if (excel.sheets.length > 1 && excel.sheets.containsKey('Sheet1')) {
    excel.delete('Sheet1');
  }
  return Uint8List.fromList(excel.encode()!);
}

String _measurementValueOnly(String value, String material, String unit) {
  final text = value.trim();
  if (text.isEmpty || (material.trim().isEmpty && unit.trim().isEmpty)) {
    return text;
  }

  // 支持正负数、小数及科学计数法；无法识别的状态值（例如 OL）保持原样。
  final match = RegExp(
    r'[-+]?(?:(?:\d+(?:\.\d*)?)|(?:\.\d+))(?:[eE][-+]?\d+)?',
  ).firstMatch(text);
  return match?.group(0) ?? text;
}

String _sheetName(int index, int unitCode, DateTime time) {
  final raw = '${index}_${unitCode}_${_compactTime(time)}'
      .replaceAll(RegExp(r'[\\/:?*\[\]]'), '_');
  return raw.length <= 31 ? raw : raw.substring(0, 31);
}

String _compactTime(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}'
    '${value.month.toString().padLeft(2, '0')}'
    '${value.day.toString().padLeft(2, '0')}'
    '${value.hour.toString().padLeft(2, '0')}'
    '${value.minute.toString().padLeft(2, '0')}'
    '${value.second.toString().padLeft(2, '0')}';

String _displayTime(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')} '
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}:'
    '${value.second.toString().padLeft(2, '0')}';
