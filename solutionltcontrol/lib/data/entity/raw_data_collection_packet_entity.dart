import 'dart:typed_data';

import 'package:solutionltcontrol/data/entity/base_entity.dart';

class RawDataCollectionPacketEntity extends BaseEntity {
  String? rawDataCollectionRecordUId;
  Uint8List? rawData;
  RawDataCollectionPacketEntity(
      {super.uid,
      super.createTime,
      super.updateTime,
      super.deleteFlag,
      this.rawDataCollectionRecordUId,
      this.rawData});

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'rawDataCollectionRecordUId': rawDataCollectionRecordUId,
      'rawData': rawData,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    rawDataCollectionRecordUId = map['rawDataCollectionRecordUId'];
    rawData = map['rawData'];
  }

  factory RawDataCollectionPacketEntity.fromMap(Map<String, dynamic> map) {
    final entity = RawDataCollectionPacketEntity();
    entity.fromMap(map);
    return entity;
  }
}
