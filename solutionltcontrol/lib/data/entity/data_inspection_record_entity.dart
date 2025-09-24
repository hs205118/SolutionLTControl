import 'base_entity.dart';
import 'dart:typed_data';
import 'data_inspection_point_entity.dart';

class DataInspectionRecordEntity extends BaseEntity {
  String? dataInsepectionClassificationUid;
  Uint8List? photo;
  DateTime? inspectionTime;
  String? location;
  String? inspecetionPerson;
  String? inspecetionName;
  String? inspecetionMark;

  ///巡检状态：0：新建（监测中）   1：监测完成
  int? inspectionStatue;
  List<DataInspectionPointEntity>? points;

  DataInspectionRecordEntity({
    super.uid,
    super.createTime,
    super.updateTime,
    super.deleteFlag,
    this.inspectionStatue,
    this.dataInsepectionClassificationUid,
    this.photo,
    this.inspectionTime,
    this.location,
    this.inspecetionPerson,
    this.inspecetionName,
    this.inspecetionMark,
  });

  @override
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'createTime': createTime?.toIso8601String(),
      'updateTime': updateTime?.toIso8601String(),
      'deleteFlag': deleteFlag,
      'dataInsepectionClassificationUid': dataInsepectionClassificationUid,
      'photo': photo,
      'inspectionTime': inspectionTime?.toIso8601String(),
      'location': location,
      'inspecetionPerson': inspecetionPerson,
      'inspecetionName': inspecetionName,
      'inspecetionMark': inspecetionMark,
      'inspectionStatue': inspectionStatue,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    dataInsepectionClassificationUid = map['dataInsepectionClassificationUid'];
    photo = map['photo'];
    inspectionTime = map['inspectionTime'] != null
        ? DateTime.parse(map['inspectionTime'])
        : null;
    location = map['location'];
    inspecetionPerson = map['inspecetionPerson'];
    inspecetionName = map['inspecetionName'];
    inspecetionMark = map['inspecetionMark'];
    inspectionStatue = map['inspectionStatue'];
  }

  factory DataInspectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataInspectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
