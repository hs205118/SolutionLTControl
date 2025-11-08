// 巡检数据追加事件
class InspectionDataAppendEvent {
  final String testPointUId;
  final String packetUId; // 数据库返回的真实 packet uid
  final DateTime receiveTime;
  final double value;

  InspectionDataAppendEvent({
    required this.testPointUId,
    required this.packetUId,
    required this.receiveTime,
    required this.value,
  });
}
