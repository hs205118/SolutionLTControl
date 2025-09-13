import 'data_base_packet_entity.dart';

class DataCollectionPacketEntity extends DataBasePacketEntity {
  String? dataCollectionRecordUId;

  DataCollectionPacketEntity({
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
    this.dataCollectionRecordUId,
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
      'dataCollectionRecordUId': dataCollectionRecordUId,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataCollectionRecordUId = map['dataCollectionRecordUId'];
  }

  factory DataCollectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
