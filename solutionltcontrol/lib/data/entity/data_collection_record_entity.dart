import 'base_entity.dart';
import 'data_collection_packet_entity.dart';

class DataCollectionRecordEntity extends BaseEntity {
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

  String get deviceName =>
      packets?.isNotEmpty == true ? packets!.first.mtName ?? '' : '';
  String get materialName =>
      packets?.isNotEmpty == true ? packets!.first.uniteName ?? '' : '';
  int get subDataCount => packets?.length ?? 0;

  @override
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'createTime': createTime?.toIso8601String(),
      'updateTime': updateTime?.toIso8601String(),
      'deleteFlag': deleteFlag,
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
