import 'data_base_packet_entity.dart';

class DataInspectionPacketEntity extends DataBasePacketEntity {
  String? dataInspectionRecordUId;

  DataInspectionPacketEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    super.mtCode,
    super.mtName,
    super.uniteCode,
    super.uniteName,
    super.decimalPlaces,
    super.value,
    this.dataInspectionRecordUId,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'createTime': createTime?.toIso8601String(),
      'updateTime': updateTime?.toIso8601String(),
      'deleteFlag': deleteFlag,
      'mtCode': mtCode,
      'mtName': mtName,
      'uniteCode': uniteCode,
      'uniteName': uniteName,
      'decimalPlaces': decimalPlaces,
      'value': value,
      'dataInspectionRecordUId': dataInspectionRecordUId,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataInspectionRecordUId = map['dataInspectionRecordUId'];
  }

  factory DataInspectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataInspectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
