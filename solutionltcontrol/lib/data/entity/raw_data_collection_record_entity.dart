import 'package:solutionltcontrol/data/entity/data_base_record_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_packet_entity.dart';

class RawDataCollectionRecordEntity extends DataBaseRecordEntity {
  String? showName;
  List<RawDataCollectionPacketEntity>? packets;

  RawDataCollectionRecordEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      super.version,
      super.userCode,
      super.dataStatus,
      super.syncStatus,
      this.showName});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'showName': showName,
      if (!bDb) 'packets': packets?.map((p) => p.toMap(bDb)).toList(),
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    showName = getMapValue(map, 'showName');
  }

  factory RawDataCollectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = RawDataCollectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
