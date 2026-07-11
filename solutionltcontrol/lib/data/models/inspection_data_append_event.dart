// 巡检数据追加事件
class InspectionDataAppendEvent {
  final String testPointUId;
  final String packetUId; // 数据库返回的真实 packet uid
  final DateTime receiveTime;
  final double value;
  final int? deviceCode;
  final int? unitCode;
  final String unitName;
  final String material;

  InspectionDataAppendEvent({
    required this.testPointUId,
    required this.packetUId,
    required this.receiveTime,
    required this.value,
    this.deviceCode,
    this.unitCode,
    this.unitName = '',
    this.material = '',
  });
}
