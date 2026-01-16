import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'word_style_manager.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../config/download_config_provider.dart';
import '../../config/download_language_provider.dart';

/// Word导出服务
///
/// 使用HTML格式生成Word兼容的文档
/// Word可以直接打开HTML格式的文件并正确显示
///
/// 格式布局：
/// - 顶部标题
/// - 照片(左) | 基本信息表格(右)
/// - 测试点数据表格（测试点名称单元格合并）
class WordExportService {
  /// 导出单个巡检记录到Word文档
  static Future<File> exportInspectionToWord(
    DataInspectionRecordEntity record,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) async {
    final fileName =
        '${_sanitizeFileName(record.inspectionName ?? 'inspection')}_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.doc';
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$fileName';
    final file = File(filePath);

    // 生成HTML格式的Word文档
    final htmlContent =
        _generateHtmlDocument([record], configProvider, langProvider);
    await file.writeAsString(htmlContent, encoding: utf8);

    return file;
  }

  /// 批量导出多个巡检记录到Word文档
  static Future<File> exportMultipleInspectionsToWord(
    List<DataInspectionRecordEntity> records,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) async {
    final fileName =
        'inspections_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.doc';
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$fileName';
    final file = File(filePath);

    final htmlContent =
        _generateHtmlDocument(records, configProvider, langProvider);
    await file.writeAsString(htmlContent, encoding: utf8);

    return file;
  }

  /// 生成HTML格式的Word文档
  static String _generateHtmlDocument(
    List<DataInspectionRecordEntity> records,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) {
    final buffer = StringBuffer();

    // HTML文档头部，使用MIME类型让Word识别
    buffer.write(WordStyleManager.documentHeader);

    for (int i = 0; i < records.length; i++) {
      buffer
          .write(_generateRecordHtml(records[i], configProvider, langProvider));

      // 添加分页符（除了最后一条）
      if (i < records.length - 1) {
        buffer.write(WordStyleManager.pageBreak);
      }
    }

    buffer.write(WordStyleManager.documentFooter);
    return buffer.toString();
  }

  /// 生成单条记录的HTML内容
  static String _generateRecordHtml(
    DataInspectionRecordEntity record,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) {
    final buffer = StringBuffer();

    // 标题
    //final title = record.inspectionName ??
    //langProvider.translate('data_inspection.unnamed_inspection');
    //buffer.write('<div class="title">${_escapeHtml(title)}</div>');

    // 基本信息表格（照片 + 信息）
    buffer.write(_generateBasicInfoHtml(record, langProvider));

    // 测试点数据表格
    if (record.points != null && record.points!.isNotEmpty) {
      buffer
          .write(_generateDataTableHtml(record, configProvider, langProvider));
    }

    // 签名行
    buffer.write(_generateSignatureHtml(langProvider));

    return buffer.toString();
  }

  /// 生成基本信息表格HTML
  static String _generateBasicInfoHtml(
    DataInspectionRecordEntity record,
    DownloadLanguageProvider langProvider,
  ) {
    final buffer = StringBuffer();

    buffer.write('<table>');
    buffer.write('<tr>');

    // 照片列
    buffer.write('<td class="photo-cell" rowspan="4">');
    if (record.photo != null && record.photo!.isNotEmpty) {
      final base64Image = base64Encode(record.photo!);
      buffer.write(
          '<img src="data:image/jpeg;base64,$base64Image" width="150" style="width: 150px; height: auto;">');
    } else {
      //无照片
      buffer.write('');
    }
    buffer.write('</td>');

    // 巡检名称
    buffer.write(
        '<td class="label-cell">${_escapeHtml(langProvider.translate('data_inspection.header.name'))}</td>');
    buffer.write(
        '<td colspan="2">${_escapeHtml(record.inspectionName ?? '')}</td>');
    buffer.write('</tr>');

    // 巡检人员
    buffer.write('<tr>');
    buffer.write(
        '<td class="label-cell">${_escapeHtml(langProvider.translate('data_inspection.header.person'))}</td>');
    buffer.write(
        '<td colspan="2">${_escapeHtml(record.inspectionPerson ?? '')}</td>');
    buffer.write('</tr>');

    // 巡检时间
    buffer.write('<tr>');
    buffer.write(
        '<td class="label-cell">${_escapeHtml(langProvider.translate('data_inspection.header.time'))}</td>');
    final timeStr = record.inspectionTime != null
        ? DateFormat('yyyy-MM-dd HH:mm:ss').format(record.inspectionTime!)
        : '';
    buffer.write('<td colspan="2">${_escapeHtml(timeStr)}</td>');
    buffer.write('</tr>');

    // 具体地址
    buffer.write('<tr>');
    buffer.write(
        '<td class="label-cell">${_escapeHtml(langProvider.translate('data_inspection.header.address'))}</td>');
    buffer.write('<td colspan="2">${_escapeHtml(record.location ?? '')}</td>');
    buffer.write('</tr>');

    buffer.write('</table>');

    return buffer.toString();
  }

  /// 生成测试点数据表格HTML
  static String _generateDataTableHtml(
    DataInspectionRecordEntity record,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) {
    final buffer = StringBuffer();

    buffer.write('<table>');

    // 表头
    buffer.write('<tr>');
    buffer.write(
        '<th>${_escapeHtml(langProvider.translate('data_inspection.header.point'))}</th>');
    buffer.write(
        '<th>${_escapeHtml(langProvider.translate('data_inspection.header.device'))}</th>');
    buffer.write(
        '<th>${_escapeHtml(langProvider.translate('data_inspection.header.value'))}</th>');
    buffer.write(
        '<th>${_escapeHtml(langProvider.translate('data_inspection.header.measure_item'))}</th>');
    buffer.write(
        '<th>${_escapeHtml(langProvider.translate('data_inspection.header.unit'))}</th>');
    buffer.write('</tr>');

    // 数据行
    for (var point in record.points!) {
      final pointName = point.pointName ??
          langProvider.translate('data_inspection.unnamed_point');
      // 优先使用配置获取设备名，否则使用 showName 或 mtName
      var deviceName = configProvider.getDeviceName(point.mtCode, point.mtName);
      if (deviceName.isEmpty) {
        deviceName = point.showName ?? point.mtName ?? '';
      }

      if (point.packets != null && point.packets!.isNotEmpty) {
        final packetCount = point.packets!.length;

        for (int i = 0; i < packetCount; i++) {
          final packet = point.packets![i];
          // 优先使用配置获取单位名，否则使用 uniteName
          var unitName = configProvider.getUniteName(
            point.mtCode,
            point.uniteCode,
            point.uniteName,
          );
          if (unitName.isEmpty) {
            unitName = point.uniteName ?? '';
          }

          buffer.write('<tr>');

          // 测试点名称（第一行显示，后续行合并）
          if (i == 0) {
            buffer.write(
                '<td class="center" rowspan="$packetCount">${_escapeHtml(pointName)}</td>');
          }

          // 其他列
          buffer.write('<td class="center">${_escapeHtml(deviceName)}</td>');
          buffer.write(
              '<td class="center">${_escapeHtml(packet.value?.toStringAsFixed(2) ?? '-')}</td>');

          String strMaterialName = configProvider.getMaterialName(
            point.mtCode,
            point.uniteCode,
            "",
          );
          buffer
              .write('<td class="center">${_escapeHtml(strMaterialName)}</td>');
          buffer.write('<td class="center">${_escapeHtml(unitName)}</td>');

          buffer.write('</tr>');
        }
      } else {
        // 没有数据
        buffer.write('<tr>');
        buffer.write('<td class="center">${_escapeHtml(pointName)}</td>');
        buffer.write('<td class="center">${_escapeHtml(deviceName)}</td>');
        buffer.write('<td class="center">-</td>');
        buffer.write('<td class="center">-</td>');
        buffer.write('<td class="center">-</td>');
        buffer.write('</tr>');
      }
    }

    buffer.write('</table>');

    return buffer.toString();
  }

  /// 生成签名行HTML
  static String _generateSignatureHtml(DownloadLanguageProvider langProvider) {
    final buffer = StringBuffer();
    final tester = langProvider.translate('word_export.signature.tester');
    final reviewer = langProvider.translate('word_export.signature.reviewer');
    final checker = langProvider.translate('word_export.signature.checker');

    buffer.write(
        '<table style="width: 100%; border: none; margin-top: 20px; font-size: 14px;">');
    buffer.write('<tr>');
    buffer.write(
        '<td style="border: none; text-align: left;">$tester: ________</td>');
    buffer.write(
        '<td style="border: none; text-align: center;">$reviewer: ____________</td>');
    buffer.write(
        '<td style="border: none; text-align: right;">$checker: _________</td>');
    buffer.write('</tr>');
    buffer.write('</table>');

    return buffer.toString();
  }

  /// 转义HTML特殊字符
  static String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  /// 清理文件名（移除非法字符）
  static String _sanitizeFileName(String fileName) {
    return fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  }
}
