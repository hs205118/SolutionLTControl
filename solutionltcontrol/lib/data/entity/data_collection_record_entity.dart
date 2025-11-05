import 'base_entity.dart';
import 'data_collection_packet_entity.dart';

class DataCollectionRecordEntity extends BaseEntity {
  String? userName;
  List<DataCollectionPacketEntity>? packets;

  DataCollectionRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.userName,
  });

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
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    userName = map['userName'];
  }

  factory DataCollectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
