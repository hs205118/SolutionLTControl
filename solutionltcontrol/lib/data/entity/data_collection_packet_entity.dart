import 'data_base_packet_entity.dart';

class DataCollectionPacketEntity extends DataBasePacketEntity {
  String? dataCollectionRecordUId;

  DataCollectionPacketEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    super.version,
    super.decimalPlaces,
    super.value,
    this.dataCollectionRecordUId,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'dataCollectionRecordUId': dataCollectionRecordUId,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataCollectionRecordUId = getMapValue(map, 'dataCollectionRecordUId');
  }

  factory DataCollectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
