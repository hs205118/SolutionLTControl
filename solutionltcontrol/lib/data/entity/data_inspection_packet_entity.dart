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
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'dataInspectionPointUId': dataInspectionPointUId,
      'points': points?.map((p) => p.toMap()).toList(),
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataInspectionPointUId = map['dataInspectionPointUId'];
  }

  factory DataInspectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataInspectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
