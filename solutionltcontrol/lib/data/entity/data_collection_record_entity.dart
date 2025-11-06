import 'package:solutionltcontrol/data/entity/data_base_record_entity.dart';

import 'base_entity.dart';
import 'data_collection_packet_entity.dart';

class DataCollectionRecordEntity extends DataBaseRecordEntity {
  String? userName;
  int collectionStatue;
  List<DataCollectionPacketEntity>? packets;

  DataCollectionRecordEntity(
      {super.uid,
      super.createTime,
      super.updateTime,
      super.deleteFlag,
      this.userName,
      this.collectionStatue = 0});

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'userName': userName,
      'collectionStatue': collectionStatue
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    userName = map['userName'];
    collectionStatue = map['collectionStatue'];
  }

  factory DataCollectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
