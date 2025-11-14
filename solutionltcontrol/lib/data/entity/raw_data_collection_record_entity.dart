import 'package:solutionltcontrol/data/entity/data_base_record_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_packet_entity.dart';

class RawDataCollectionRecordEntity extends DataBaseRecordEntity {
  List<RawDataCollectionPacketEntity>? packets;

  RawDataCollectionRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    super.userName,
    super.dataStatus,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
  }

  factory RawDataCollectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = RawDataCollectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
