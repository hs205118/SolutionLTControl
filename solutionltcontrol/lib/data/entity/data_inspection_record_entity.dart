import 'package:solutionltcontrol/data/entity/data_base_record_entity.dart';
import 'dart:typed_data';
import 'data_inspection_point_entity.dart';

class DataInspectionRecordEntity extends DataBaseRecordEntity {
  Uint8List? photo;
  DateTime? inspectionTime;
  String? location;
  String? inspecetionPerson;
  String? inspecetionName;
  String? inspecetionMark;

  List<DataInspectionPointEntity>? points;

  DataInspectionRecordEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    super.version,
    super.userName,
    super.dataStatus,
    super.syncStatus,
    this.photo,
    this.inspectionTime,
    this.location,
    this.inspecetionPerson,
    this.inspecetionName,
    this.inspecetionMark,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'photo': photo,
      'inspectionTime': inspectionTime?.toIso8601String(),
      'location': location,
      'inspecetionPerson': inspecetionPerson,
      'inspecetionName': inspecetionName,
      'inspecetionMark': inspecetionMark,
      if (!bDb) 'points': points?.map((p) => p.toMap(bDb)).toList(),
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    photo = map['photo'];
    inspectionTime = parseDateTime(map['inspectionTime']);
    location = map['location'];
    inspecetionPerson = map['inspecetionPerson'];
    inspecetionName = map['inspecetionName'];
    inspecetionMark = map['inspecetionMark'];
  }

  factory DataInspectionRecordEntity.fromMap(Map<String, dynamic> map) {
    final entity = DataInspectionRecordEntity();
    entity.fromMap(map);
    return entity;
  }
}
