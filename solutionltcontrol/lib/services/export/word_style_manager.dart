/// Word导出样式管理器
class WordStyleManager {
  /// 获取Word导出样式CSS
  static String get cssStyles => '''
<style>
body {
  font-family: "Microsoft YaHei", "SimSun", Arial, sans-serif;
  font-size: 12pt;
}
table {
  border-collapse: collapse;
  width: 100%;
  margin: 10px 0;
}
td, th {
  border: 1px solid #000;
  padding: 8px;
  vertical-align: middle;
}
th {
  background-color: #D3D3D3;
  font-weight: bold;
  text-align: center;
}
.title {
  text-align: center;
  font-size: 20pt;
  font-weight: bold;
  margin: 20px 0;
}
.label-cell {
  background-color: #F0F0F0;
  font-weight: bold;
  width: 25%;
}
.photo-cell {
  width: 20%;
  text-align: center;
  vertical-align: middle;
}
.center {
  text-align: center;
}
.page-break {
  page-break-after: always;
}
</style>
''';

  /// 获取HTML文档头部，包含必要的Word命名空间和样式
  static String get documentHeader => '''
<html xmlns:o='urn:schemas-microsoft-com:office:office' 
      xmlns:w='urn:schemas-microsoft-com:office:word' 
      xmlns='http://www.w3.org/TR/REC-html40'>
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Type" content="text/html; charset=utf-8">
<title>巡检报告</title>
$cssStyles
</head>
<body>
''';

  /// 获取HTML文档尾部
  static String get documentFooter => '</body></html>';

  /// 获取分页符HTML
  static String get pageBreak => '<div class="page-break"></div>';
}
