// 修改时间：2026-03-16  修改原因：改为生成真正的 .docx（Open XML/ZIP）格式，替代原先 HTML 伪装的 .doc，解决微信等 App 无法打开的问题
// 修改时间：2026-03-17  修改原因：全部单元格段落显式设置 spacing before/after=0，修复手机端 Word 渲染器默认段落间距导致图片和测试点名称超出单元格底部边框的问题
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../config/download_config_provider.dart';
import '../../config/download_language_provider.dart';

/// Word 导出服务
///
/// 生成符合 OOXML 规范的真正 .docx 文件（ZIP + XML 结构）。
/// 格式布局（与原版完全一致）：
/// - 照片(左) | 基本信息表格(右，4 行：名称/人员/时间/地址)
/// - 测试点数据表格（测试点名称单元格纵向合并）
/// - 签名行（测试人 / 审核人 / 检查人）
class WordExportService {
  // ────────────────────────────────────────────────────────────────
  // 公开 API
  // ────────────────────────────────────────────────────────────────

  /// 导出单个巡检记录到 .docx 文档
  static Future<File> exportInspectionToWord(
    DataInspectionRecordEntity record,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) async {
    final fileName =
        '${_sanitizeFileName(record.inspectionName ?? 'inspection')}_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.docx';
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$fileName';
    final file = File(filePath);

    final bytes = _buildDocx([record], configProvider, langProvider);
    await file.writeAsBytes(bytes);
    return file;
  }

  /// 批量导出多个巡检记录到 .docx 文档
  static Future<File> exportMultipleInspectionsToWord(
    List<DataInspectionRecordEntity> records,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) async {
    final fileName =
        'inspections_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.docx';
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$fileName';
    final file = File(filePath);

    final bytes = _buildDocx(records, configProvider, langProvider);
    await file.writeAsBytes(bytes);
    return file;
  }

  // ────────────────────────────────────────────────────────────────
  // 核心：组装 docx ZIP 包
  // ────────────────────────────────────────────────────────────────

  static Uint8List _buildDocx(
    List<DataInspectionRecordEntity> records,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) {
    // 收集图片资源（每条记录最多 1 张照片）
    // imageIndex 从 1 开始，对应 word/media/image{n}.jpeg
    final List<Uint8List> images = [];
    for (final r in records) {
      if (r.photo != null && r.photo!.isNotEmpty) {
        images.add(Uint8List.fromList(r.photo!));
      } else {
        images.add(Uint8List(0)); // 占位，表示该记录无图
      }
    }

    // 生成 document.xml body 内容
    final bodyXml =
        _buildBodyXml(records, configProvider, langProvider, images);

    // 生成 document.xml relationships（图片关联）
    final docRelsXml = _buildDocumentRelsXml(images);

    // 生成 [Content_Types].xml
    final contentTypesXml = _buildContentTypesXml(images);

    // 打包 ZIP
    final archive = Archive();

    _addText(archive, '[Content_Types].xml', contentTypesXml);
    _addText(archive, '_rels/.rels', _relsEntry);
    _addText(archive, 'word/document.xml', _wrapDocument(bodyXml));
    _addText(archive, 'word/_rels/document.xml.rels', docRelsXml);
    _addText(archive, 'word/styles.xml', _stylesXml);
    _addText(archive, 'docProps/app.xml', _appXml);
    _addText(archive, 'docProps/core.xml', _buildCoreXml());

    // 添加图片文件
    for (int i = 0; i < images.length; i++) {
      if (images[i].isNotEmpty) {
        archive.addFile(
          ArchiveFile(
            'word/media/image${i + 1}.jpeg',
            images[i].length,
            images[i],
          ),
        );
      }
    }

    final encoder = ZipEncoder();
    return Uint8List.fromList(encoder.encode(archive) ?? []);
  }

  // ────────────────────────────────────────────────────────────────
  // Body XML 构建
  // ────────────────────────────────────────────────────────────────

  static String _buildBodyXml(
    List<DataInspectionRecordEntity> records,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
    List<Uint8List> images,
  ) {
    final buf = StringBuffer();

    for (int i = 0; i < records.length; i++) {
      final record = records[i];
      final hasPhoto = images[i].isNotEmpty;

      // 基本信息表格（照片 + 4 行信息）
      buf.write(_buildInfoTable(record, langProvider, hasPhoto, i + 1));

      // 空段落间隔
      buf.write('<w:p/>');

      // 测试点数据表格
      if (record.points != null && record.points!.isNotEmpty) {
        buf.write(_buildDataTable(record, configProvider, langProvider));
        buf.write('<w:p/>');
      }

      // 签名行表格
      buf.write(_buildSignatureTable(langProvider));

      // 多条记录之间插入分页符
      if (i < records.length - 1) {
        buf.write(_pageBreakParagraph);
      }
    }

    return buf.toString();
  }

  // ────────────────────────────────────────────────────────────────
  // 基本信息表格（照片左 | 名称/人员/时间/地址 右）
  // ────────────────────────────────────────────────────────────────

  static String _buildInfoTable(
    DataInspectionRecordEntity record,
    DownloadLanguageProvider langProvider,
    bool hasPhoto,
    int imageIndex, // 1-based
  ) {
    final nameLbl = _esc(langProvider.translate('data_inspection.header.name'));
    final personLbl =
        _esc(langProvider.translate('data_inspection.header.person'));
    final timeLbl = _esc(langProvider.translate('data_inspection.header.time'));
    final addressLbl =
        _esc(langProvider.translate('data_inspection.header.address'));

    final nameVal = _esc(record.inspectionName ?? '');
    final personVal = _esc(record.inspectionPerson ?? '');
    final timeVal = record.inspectionTime != null
        ? _esc(DateFormat('yyyy-MM-dd HH:mm:ss').format(record.inspectionTime!))
        : '';
    final addressVal = _esc(record.location ?? '');

    // 图片列宽 2000 twips ≈ 3.5 cm，其余列平分剩余
    const photoColW = 2000;
    const labelColW = 1800;
    const valueColW = 3500;

    final buf = StringBuffer();
    buf.write('<w:tbl>');
    buf.write(_tblPr(photoColW + labelColW + valueColW));

    // 行1：照片(rowspan=4) | 名称标签 | 名称值
    buf.write('<w:tr>');
    if (hasPhoto) {
      buf.write(_photoCell(imageIndex, photoColW));
    } else {
      buf.write(_emptyVMergeStartCell(photoColW));
    }
    buf.write(_labelCell(nameLbl, labelColW));
    buf.write(_valueCell(nameVal, valueColW));
    buf.write('</w:tr>');

    // 行2：(照片 vMerge 延续) | 人员标签 | 人员值
    buf.write('<w:tr>');
    buf.write(_vMergeContinueCell(photoColW));
    buf.write(_labelCell(personLbl, labelColW));
    buf.write(_valueCell(personVal, valueColW));
    buf.write('</w:tr>');

    // 行3：(照片 vMerge 延续) | 时间标签 | 时间值
    buf.write('<w:tr>');
    buf.write(_vMergeContinueCell(photoColW));
    buf.write(_labelCell(timeLbl, labelColW));
    buf.write(_valueCell(timeVal, valueColW));
    buf.write('</w:tr>');

    // 行4：(照片 vMerge 延续) | 地址标签 | 地址值
    buf.write('<w:tr>');
    buf.write(_vMergeContinueCell(photoColW));
    buf.write(_labelCell(addressLbl, labelColW));
    buf.write(_valueCell(addressVal, valueColW));
    buf.write('</w:tr>');

    buf.write('</w:tbl>');
    return buf.toString();
  }

  // ────────────────────────────────────────────────────────────────
  // 测试点数据表格
  // ────────────────────────────────────────────────────────────────

  static String _buildDataTable(
    DataInspectionRecordEntity record,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider langProvider,
  ) {
    final hPoint = _esc(langProvider.translate('data_inspection.header.point'));
    final hDevice =
        _esc(langProvider.translate('data_inspection.header.device'));
    final hValue = _esc(langProvider.translate('data_inspection.header.value'));
    final hMeasure =
        _esc(langProvider.translate('data_inspection.header.measure_item'));
    final hUnit = _esc(langProvider.translate('data_inspection.header.unit'));

    // 5 列宽度（均分 7300 twips ≈ A4 正文宽）
    const w1 = 1800; // 测试点
    const w2 = 1500; // 设备
    const w3 = 1200; // 数值
    const w4 = 1500; // 测量项
    const w5 = 1300; // 单位

    final buf = StringBuffer();
    buf.write('<w:tbl>');
    buf.write(_tblPr(w1 + w2 + w3 + w4 + w5));

    // 表头行（灰色背景 + 加粗居中）
    buf.write('<w:tr>');
    buf.write(_headerCell(hPoint, w1));
    buf.write(_headerCell(hDevice, w2));
    buf.write(_headerCell(hValue, w3));
    buf.write(_headerCell(hMeasure, w4));
    buf.write(_headerCell(hUnit, w5));
    buf.write('</w:tr>');

    // 数据行
    for (final point in record.points!) {
      final pointName = _esc(point.pointName ??
          langProvider.translate('data_inspection.unnamed_point'));

      var deviceName = configProvider.getDeviceName(point.mtCode, point.mtName);
      if (deviceName.isEmpty) {
        deviceName = point.showName ?? point.mtName ?? '';
      }
      final deviceNameEsc = _esc(deviceName);

      if (point.packets != null && point.packets!.isNotEmpty) {
        final packetCount = point.packets!.length;

        for (int i = 0; i < packetCount; i++) {
          final packet = point.packets![i];

          var unitName = configProvider.getUniteName(
            point.mtCode,
            point.uniteCode,
            point.uniteName,
          );
          if (unitName.isEmpty) {
            unitName = point.uniteName ?? '';
          }

          final String strMaterialName = _esc(configProvider.getMaterialName(
            point.mtCode,
            point.uniteCode,
            '',
          ));
          final valueStr = _esc(packet.value?.toStringAsFixed(2) ?? '-');
          final unitEsc = _esc(unitName);

          buf.write('<w:tr>');

          // 测试点名称：第一行用 vMerge restart，后续行用 continue
          if (i == 0) {
            buf.write(_vMergeStartCell(pointName, w1, packetCount));
          } else {
            buf.write(_vMergeContinueCell(w1));
          }

          buf.write(_dataCell(deviceNameEsc, w2));
          buf.write(_dataCell(valueStr, w3));
          buf.write(_dataCell(strMaterialName, w4));
          buf.write(_dataCell(unitEsc, w5));
          buf.write('</w:tr>');
        }
      } else {
        // 无数据行
        buf.write('<w:tr>');
        buf.write(_dataCell(pointName, w1));
        buf.write(_dataCell(deviceNameEsc, w2));
        buf.write(_dataCell('-', w3));
        buf.write(_dataCell('-', w4));
        buf.write(_dataCell('-', w5));
        buf.write('</w:tr>');
      }
    }

    buf.write('</w:tbl>');
    return buf.toString();
  }

  // ────────────────────────────────────────────────────────────────
  // 签名行表格（测试人 / 审核人 / 检查人）
  // ────────────────────────────────────────────────────────────────

  static String _buildSignatureTable(DownloadLanguageProvider langProvider) {
    final tester = _esc(langProvider.translate('word_export.signature.tester'));
    final reviewer =
        _esc(langProvider.translate('word_export.signature.reviewer'));
    final checker =
        _esc(langProvider.translate('word_export.signature.checker'));

    const colW = 2400;
    final buf = StringBuffer();
    buf.write('<w:tbl>');
    buf.write(_tblPrNoBorder(colW * 3));
    buf.write('<w:tr>');
    buf.write(_signatureCell('$tester: ________', colW, 'left'));
    buf.write(_signatureCell('$reviewer: ____________', colW, 'center'));
    buf.write(_signatureCell('$checker: _________', colW, 'right'));
    buf.write('</w:tr>');
    buf.write('</w:tbl>');
    return buf.toString();
  }

  // ────────────────────────────────────────────────────────────────
  // 单元格构建助手
  // ────────────────────────────────────────────────────────────────

  // 修改时间：2026-03-17  修改原因：vAlign 改为 top，与测试点列保持一致，避免手机端图片偏下
  /// 照片单元格（纵向 rowspan 4，通过 vMerge restart 实现）
  static String _photoCell(int imageIndex, int w) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:vMerge w:val="restart"/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
    <w:vAlign w:val="top"/>
  </w:tcPr>
  <w:p>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>
    <w:r>
      <w:rPr/>
      <w:drawing>
        <wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
                   distT="0" distB="0" distL="0" distR="0">
          <wp:extent cx="1701800" cy="1701800"/>
          <wp:effectExtent l="0" t="0" r="0" b="0"/>
          <wp:docPr id="$imageIndex" name="Image$imageIndex"/>
          <wp:cNvGraphicFramePr>
            <a:graphicFrameLocks xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                                 noChangeAspect="1"/>
          </wp:cNvGraphicFramePr>
          <a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
            <a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
              <pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
                <pic:nvPicPr>
                  <pic:cNvPr id="$imageIndex" name="Image$imageIndex"/>
                  <pic:cNvPicPr/>
                </pic:nvPicPr>
                <pic:blipFill>
                  <a:blip r:embed="rId${100 + imageIndex}"
                          xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"/>
                  <a:stretch><a:fillRect/></a:stretch>
                </pic:blipFill>
                <pic:spPr>
                  <a:xfrm>
                    <a:off x="0" y="0"/>
                    <a:ext cx="1701800" cy="1701800"/>
                  </a:xfrm>
                  <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
                </pic:spPr>
              </pic:pic>
            </a:graphicData>
          </a:graphic>
        </wp:inline>
      </w:drawing>
    </w:r>
  </w:p>
</w:tc>''';
  }

  /// 无图片时的照片占位单元格（vMerge restart）
  static String _emptyVMergeStartCell(int w) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:vMerge w:val="restart"/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
  </w:tcPr>
  <w:p/>
</w:tc>''';
  }

  /// vMerge 延续单元格（照片行 2/3/4 复用）
  static String _vMergeContinueCell(int w) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:vMerge/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
  </w:tcPr>
  <w:p/>
</w:tc>''';
  }

  /// 标签单元格（浅灰背景 + 加粗）
  static String _labelCell(String text, int w) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
    <w:shd w:val="clear" w:color="auto" w:fill="F0F0F0"/>
  </w:tcPr>
  <w:p>
    <w:pPr><w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>
    <w:r>
      <w:rPr><w:b/></w:rPr>
      <w:t xml:space="preserve">$text</w:t>
    </w:r>
  </w:p>
</w:tc>''';
  }

  /// 普通值单元格
  static String _valueCell(String text, int w) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
  </w:tcPr>
  <w:p>
    <w:pPr><w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>
    <w:r>
      <w:t xml:space="preserve">$text</w:t>
    </w:r>
  </w:p>
</w:tc>''';
  }

  /// 表头单元格（深灰背景 + 加粗 + 居中）
  static String _headerCell(String text, int w) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
    <w:shd w:val="clear" w:color="auto" w:fill="D3D3D3"/>
  </w:tcPr>
  <w:p>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>
    <w:r>
      <w:rPr><w:b/></w:rPr>
      <w:t xml:space="preserve">$text</w:t>
    </w:r>
  </w:p>
</w:tc>''';
  }

  /// 数据单元格（居中）
  static String _dataCell(String text, int w) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
  </w:tcPr>
  <w:p>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>
    <w:r>
      <w:t xml:space="preserve">$text</w:t>
    </w:r>
  </w:p>
</w:tc>''';
  }

  // 修改时间：2026-03-17  修改原因：vAlign 改为 top，避免手机端将文字定位到合并区域总高度的垂直中心导致视觉上偏下
  /// vMerge restart 单元格（测试点名称，合并 n 行）
  static String _vMergeStartCell(String text, int w, int rowspan) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:vMerge w:val="restart"/>
    <w:tcBorders>${_allBorders()}</w:tcBorders>
    <w:vAlign w:val="top"/>
  </w:tcPr>
  <w:p>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>
    <w:r>
      <w:t xml:space="preserve">$text</w:t>
    </w:r>
  </w:p>
</w:tc>''';
  }

  /// 签名单元格（无边框）
  static String _signatureCell(String text, int w, String align) {
    return '''
<w:tc>
  <w:tcPr>
    <w:tcW w:w="$w" w:type="dxa"/>
    <w:tcBorders>
      <w:top w:val="none" w:sz="0" w:space="0" w:color="auto"/>
      <w:left w:val="none" w:sz="0" w:space="0" w:color="auto"/>
      <w:bottom w:val="none" w:sz="0" w:space="0" w:color="auto"/>
      <w:right w:val="none" w:sz="0" w:space="0" w:color="auto"/>
    </w:tcBorders>
  </w:tcPr>
  <w:p>
    <w:pPr><w:jc w:val="$align"/><w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>
    <w:r>
      <w:t xml:space="preserve">$text</w:t>
    </w:r>
  </w:p>
</w:tc>''';
  }

  // ────────────────────────────────────────────────────────────────
  // 表格属性
  // ────────────────────────────────────────────────────────────────

  static String _tblPr(int totalW) => '''
<w:tblPr>
  <w:tblW w:w="$totalW" w:type="dxa"/>
  <w:tblBorders>${_allBorders()}</w:tblBorders>
  <w:tblCellMar>
    <w:top w:w="80" w:type="dxa"/>
    <w:left w:w="110" w:type="dxa"/>
    <w:bottom w:w="80" w:type="dxa"/>
    <w:right w:w="110" w:type="dxa"/>
  </w:tblCellMar>
</w:tblPr>''';

  static String _tblPrNoBorder(int totalW) => '''
<w:tblPr>
  <w:tblW w:w="$totalW" w:type="dxa"/>
  <w:tblBorders>
    <w:top w:val="none" w:sz="0" w:space="0" w:color="auto"/>
    <w:left w:val="none" w:sz="0" w:space="0" w:color="auto"/>
    <w:bottom w:val="none" w:sz="0" w:space="0" w:color="auto"/>
    <w:right w:val="none" w:sz="0" w:space="0" w:color="auto"/>
    <w:insideH w:val="none" w:sz="0" w:space="0" w:color="auto"/>
    <w:insideV w:val="none" w:sz="0" w:space="0" w:color="auto"/>
  </w:tblBorders>
</w:tblPr>''';

  static String _allBorders() => '''
<w:top w:val="single" w:sz="4" w:space="0" w:color="000000"/>
<w:left w:val="single" w:sz="4" w:space="0" w:color="000000"/>
<w:bottom w:val="single" w:sz="4" w:space="0" w:color="000000"/>
<w:right w:val="single" w:sz="4" w:space="0" w:color="000000"/>''';

  // ────────────────────────────────────────────────────────────────
  // 分页符段落
  // ────────────────────────────────────────────────────────────────

  static const String _pageBreakParagraph = '''
<w:p>
  <w:r>
    <w:br w:type="page"/>
  </w:r>
</w:p>''';

  // ────────────────────────────────────────────────────────────────
  // docx 文件内容生成
  // ────────────────────────────────────────────────────────────────

  static String _wrapDocument(String body) =>
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:wpc="http://schemas.microsoft.com/office/word/2010/wordprocessingCanvas"
            xmlns:cx="http://schemas.microsoft.com/office/drawing/2014/chartex"
            xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"
            xmlns:aink="http://schemas.microsoft.com/office/drawing/2016/ink"
            xmlns:am3d="http://schemas.microsoft.com/office/drawing/2017/model3d"
            xmlns:o="urn:schemas-microsoft-com:office:office"
            xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
            xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"
            xmlns:v="urn:schemas-microsoft-com:vml"
            xmlns:wp14="http://schemas.microsoft.com/office/word/2010/wordprocessingDrawing"
            xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
            xmlns:w10="urn:schemas-microsoft-com:office:word"
            xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
            xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml"
            xmlns:w15="http://schemas.microsoft.com/office/word/2012/wordml"
            xmlns:w16cex="http://schemas.microsoft.com/office/word/2018/wordml/cex"
            xmlns:w16cid="http://schemas.microsoft.com/office/word/2016/wordml/cid"
            xmlns:w16="http://schemas.microsoft.com/office/word/2018/wordml"
            xmlns:w16sdtdh="http://schemas.microsoft.com/office/word/2020/wordml/sdtdatahash"
            xmlns:w16se="http://schemas.microsoft.com/office/word/2015/wordml/symex"
            xmlns:wpg="http://schemas.microsoft.com/office/word/2010/wordprocessingGroup"
            xmlns:wpi="http://schemas.microsoft.com/office/word/2010/wordprocessingInk"
            xmlns:wne="http://schemas.microsoft.com/office/word/2006/wordml"
            xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape"
            mc:Ignorable="w14 w15 w16se w16cid w16 w16cex w16sdtdh wp14">
  <w:body>
$body
    <w:sectPr>
      <w:pgSz w:w="12240" w:h="15840"/>
      <w:pgMar w:top="1440" w:right="1800" w:bottom="1440" w:left="1800"
               w:header="720" w:footer="720" w:gutter="0"/>
    </w:sectPr>
  </w:body>
</w:document>''';

  static String _buildDocumentRelsXml(List<Uint8List> images) {
    final buf = StringBuffer();
    buf.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
        '  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>\n');

    for (int i = 0; i < images.length; i++) {
      if (images[i].isNotEmpty) {
        buf.write('  <Relationship Id="rId${100 + i + 1}" '
            'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
            'Target="media/image${i + 1}.jpeg"/>\n');
      }
    }

    buf.write('</Relationships>');
    return buf.toString();
  }

  static String _buildContentTypesXml(List<Uint8List> images) {
    final buf = StringBuffer();
    buf.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\n'
        '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\n'
        '  <Default Extension="xml" ContentType="application/xml"/>\n');

    bool hasJpeg = images.any((b) => b.isNotEmpty);
    if (hasJpeg) {
      buf.write('  <Default Extension="jpeg" ContentType="image/jpeg"/>\n');
    }

    buf.write(
        '  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>\n'
        '  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>\n'
        '  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>\n'
        '  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>\n'
        '</Types>');
    return buf.toString();
  }

  static String _buildCoreXml() {
    final now =
        DateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'").format(DateTime.now().toUtc());
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"'
        ' xmlns:dc="http://purl.org/dc/elements/1.1/"'
        ' xmlns:dcterms="http://purl.org/dc/terms/"'
        ' xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">\n'
        '  <dc:creator>SolutionLTControl</dc:creator>\n'
        '  <dcterms:created xsi:type="dcterms:W3CDTF">$now</dcterms:created>\n'
        '</cp:coreProperties>';
  }

  static const String _relsEntry =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
      '  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>\n'
      '  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>\n'
      '  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>\n'
      '</Relationships>';

  static const String _appXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">\n'
      '  <Application>SolutionLTControl</Application>\n'
      '</Properties>';

  // 修改时间：2026-03-17  修改原因：添加 pPrDefault 强制段落间距为 0，避免手机端 Word 渲染器默认间距导致内容超出单元格底部
  static const String _stylesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">\n'
      '  <w:docDefaults>\n'
      '    <w:rPrDefault>\n'
      '      <w:rPr>\n'
      '        <w:rFonts w:ascii="Microsoft YaHei" w:hAnsi="Microsoft YaHei" w:eastAsia="Microsoft YaHei" w:cs="Microsoft YaHei"/>\n'
      '        <w:sz w:val="24"/>\n'
      '        <w:szCs w:val="24"/>\n'
      '      </w:rPr>\n'
      '    </w:rPrDefault>\n'
      '    <w:pPrDefault>\n'
      '      <w:pPr>\n'
      '        <w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/>\n'
      '      </w:pPr>\n'
      '    </w:pPrDefault>\n'
      '  </w:docDefaults>\n'
      '  <w:style w:type="paragraph" w:default="1" w:styleId="Normal">\n'
      '    <w:name w:val="Normal"/>\n'
      '    <w:pPr>\n'
      '      <w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/>\n'
      '    </w:pPr>\n'
      '  </w:style>\n'
      '</w:styles>';

  // ────────────────────────────────────────────────────────────────
  // ZIP 工具
  // ────────────────────────────────────────────────────────────────

  static void _addText(Archive archive, String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  // ────────────────────────────────────────────────────────────────
  // 通用工具
  // ────────────────────────────────────────────────────────────────

  /// XML 特殊字符转义
  static String _esc(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  /// 清理文件名（移除非法字符）
  static String _sanitizeFileName(String fileName) {
    return fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  }
}
