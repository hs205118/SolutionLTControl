import 'base_entity.dart';
import 'data_inspection_packet_entity.dart';

class DataInspectionPointEntity extends BaseEntity {
  String? dataInspectionRecordUId;
  String? pointName;
  String? pointMark;
  int? pointOrder;
  List<DataInspectionPacketEntity>? packets;

  DataInspectionPointEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.dataInspectionRecordUId,
    this.pointName,
    this.pointMark,
    this.pointOrder = 0,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'createTime': createTime?.toIso8601String(),
      'updateTime': updateTime?.toIso8601String(),
      'deleteFlag': deleteFlag,
      'dataInspectionRecordUId': dataInspectionRecordUId,
      'pointName': pointName,
      'pointMark': pointMark,
      'pointOrder': pointOrder,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataInspectionRecordUId = map['dataInspectionRecordUId'];
    pointName = map['pointName'];
    pointMark = map['pointMark'];
    pointOrder = map['pointOrder'] ?? 0;
  }

  factory DataInspectionPointEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataInspectionPointEntity();
    entity.fromMap(map);
    return entity;
  }
}
