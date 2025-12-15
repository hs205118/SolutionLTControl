import 'data_base_packet_entity.dart';

class DataInspectionPacketEntity extends DataBasePacketEntity {
  String? dataInspectionPointUId;
  List<DataInspectionPacketEntity>? points;

  DataInspectionPacketEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    super.decimalPlaces,
    super.value,
    this.dataInspectionPointUId,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'dataInspectionPointUId': dataInspectionPointUId,
      if (!bDb) 'points': points?.map((p) => p.toMap(bDb)).toList(),
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataInspectionPointUId = getMapValue(map, 'dataInspectionPointUId');
  }

  factory DataInspectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataInspectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
