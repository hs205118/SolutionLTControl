/// 已解析的数据
class ParsedData {
  /// 数据源 ID
  String sourceId;

  ///设备名字
  String deviceName;

  ///单位名字
  String unitName;

  String material;

  /// 产品代码 (MtypeCode)，例如 0x11 表示透光率仪
  final int mtypeCode;

  /// 产品功能代码 (DtypeCode)，例如 0x12 紫外透光率
  final int dtypeCode;

  /// 对应的值
  final double dValue;

  ///对应dValue字符串的值（需要保留N位小数）
  final String strValue;

  ///数据解析到的时间
  final DateTime timestamp;

  ParsedData({
    required this.mtypeCode,
    required this.dtypeCode,
    required this.dValue,
    required this.strValue,
    required this.timestamp,
  }) : sourceId = '',
       deviceName = '',
       unitName = '',
       material = '';

  @override
  String toString() =>
      'ParsedData(source:$mtypeCode, value:$dValue, time:$timestamp)';
}
