import 'dart:typed_data';
import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';

class RawDataCollectionPacketEntity extends BaseSyncEntity {
  String? rawDataCollectionRecordUId;
  Uint8List? rawData;
  RawDataCollectionPacketEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      super.version,
      this.rawDataCollectionRecordUId,
      this.rawData});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'rawDataCollectionRecordUId': rawDataCollectionRecordUId,
      'rawData': rawData,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    rawDataCollectionRecordUId = getMapValue(map, 'rawDataCollectionRecordUId');
    rawData = getMapValue(map, 'rawData');
  }

  factory RawDataCollectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = RawDataCollectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
