/// 已解析的数据
class ParsedData {
  ///这个连接来自哪个连接ID
  String connectionId;

  ///这个连接对应哪个硬件设备 对于蓝牙 是mac地址 永远不变化
  String deviceId;

  /// 数据源 ID （connectionId + deviceCode + unitCode)相同
  /// 则认为这个数据包要存储到同一个曲线中
  String deviceGroupId;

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

  ///保留的小数点位数
  final int nDecimalPlaces;

  ///数据解析到的时间
  final DateTime timestamp;

  //临时加进来的一个显示的名字 如蓝牙设备连接时显示的名字
  String showName = '';

  ParsedData({
    required this.deviceId,
    required this.connectionId,
    required this.mtypeCode,
    required this.dtypeCode,
    required this.dValue,
    required this.strValue,
    required this.nDecimalPlaces,
    required this.timestamp,
  })  : deviceGroupId = '',
        deviceName = '',
        unitName = '',
        material = '';

  @override
  String toString() =>
      'ParsedData(source:$mtypeCode, value:$dValue, time:$timestamp)';
}
