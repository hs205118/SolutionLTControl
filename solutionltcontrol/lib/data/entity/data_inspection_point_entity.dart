import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';
import 'data_inspection_packet_entity.dart';

class DataInspectionPointEntity extends BaseSyncEntity {
  int? mtCode;
  String? mtName;
  int? uniteCode;
  String? uniteName;
  String? dataInspectionRecordUId;
  String? pointName;
  String? pointMark;
  int? pointOrder;
  List<DataInspectionPacketEntity>? packets;
  String? showName;

  DataInspectionPointEntity(
      {super.uid,
      super.createDateTime,
      super.updateDateTime,
      super.isDeleted,
      super.version,
      this.mtCode,
      this.mtName,
      this.uniteCode,
      this.uniteName,
      this.dataInspectionRecordUId,
      this.pointName,
      this.pointMark,
      this.pointOrder = 0,
      this.showName});

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'mtCode': mtCode,
      'mtName': mtName,
      'uniteCode': uniteCode,
      'uniteName': uniteName,
      'dataInspectionRecordUId': dataInspectionRecordUId,
      'pointName': pointName,
      'pointMark': pointMark,
      'pointOrder': pointOrder,
      'showName': showName,
      if (!bDb) 'packets': packets?.map((p) => p.toMap(bDb)).toList(),
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataInspectionRecordUId = getMapValue(map, 'dataInspectionRecordUId');
    pointName = getMapValue(map, 'pointName');
    pointMark = getMapValue(map, 'pointMark');
    pointOrder = parseIntFromDynamic(getMapValue(map, 'pointOrder')) ?? 0;
    mtCode = parseIntFromDynamic(getMapValue(map, 'mtCode'));
    mtName = getMapValue(map, 'mtName');
    uniteCode = parseIntFromDynamic(getMapValue(map, 'uniteCode'));
    uniteName = getMapValue(map, 'uniteName');
    showName = getMapValue(map, 'showName');
    final packetValues = getMapValue(map, 'packets');
    if (packetValues is List) {
      packets = packetValues
          .whereType<Map>()
          .map((item) => DataInspectionPacketEntity.fromMap(
                Map<String, dynamic>.from(item),
              ))
          .toList();
    }
  }

  factory DataInspectionPointEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataInspectionPointEntity();
    entity.fromMap(map);
    return entity;
  }
}
