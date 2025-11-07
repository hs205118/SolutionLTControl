import 'package:solutionltcontrol/data/entity/data_base_record_entity.dart';
import 'data_collection_packet_entity.dart';

class DataCollectionRecordEntity extends DataBaseRecordEntity {
  int? mtCode;
  String? mtName;
  int? uniteCode;
  String? uniteName;
  List<DataCollectionPacketEntity>? packets;

  DataCollectionRecordEntity(
      {super.uid,
      super.createTime,
      super.updateTime,
      super.deleteFlag,
      super.userName,
      super.dataStatus,
      this.mtCode,
      this.mtName,
      this.uniteCode,
      this.uniteName});

  @override
  Map<String, dynamic> toMap() {
    return {
      ...super.toMap(),
      'mtCode': mtCode,
      'mtName': mtName,
      'uniteCode': uniteCode,
      'uniteName': uniteName
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    mtCode = map['mtCode'];
    mtName = map['mtName'];
    uniteCode = map['uniteCode'];
    uniteName = map['uniteName'];
  }

  factory DataCollectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
