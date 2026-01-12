import 'data_base_packet_entity.dart';

class DataCollectionPacketEntity extends DataBasePacketEntity {
  String? dataCollectionRecordUId;
  int? uniteCode;
  String? uniteName;

  DataCollectionPacketEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    super.version,
    super.decimalPlaces,
    super.value,
    this.dataCollectionRecordUId,
    this.uniteCode,
    this.uniteName,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'dataCollectionRecordUId': dataCollectionRecordUId,
      'uniteCode': uniteCode,
      'uniteName': uniteName,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataCollectionRecordUId = getMapValue(map, 'dataCollectionRecordUId');
    uniteCode = parseIntFromDynamic(getMapValue(map, 'uniteCode'));
    uniteName = getMapValue(map, 'uniteName');
  }

  factory DataCollectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
