import 'package:solutionltcontrol/data/entity/data_base_record_entity.dart';
import 'data_collection_packet_entity.dart';

class DataCollectionRecordEntity extends DataBaseRecordEntity {
  int? mtCode;
  String? mtName;
  int? uniteCode;
  String? uniteName;
  String? showName;

  List<DataCollectionPacketEntity>? packets;

  DataCollectionRecordEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      super.version,
      super.userCode,
      super.dataStatus,
      super.syncStatus,
      this.mtCode,
      this.mtName,
      this.uniteCode,
      this.uniteName,
      this.showName});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'mtCode': mtCode,
      'mtName': mtName,
      'uniteCode': uniteCode,
      'uniteName': uniteName,
      'showName': showName,
      if (!bDb) 'packets': packets?.map((p) => p.toMap(bDb)).toList(),
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    mtCode = parseIntFromDynamic(getMapValue(map, 'mtCode'));
    mtName = getMapValue(map, 'mtName');
    uniteCode = parseIntFromDynamic(getMapValue(map, 'uniteCode'));
    uniteName = getMapValue(map, 'uniteName');
    showName = getMapValue(map, 'showName');
  }

  factory DataCollectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataCollectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
