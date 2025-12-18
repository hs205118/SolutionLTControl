import 'package:solutionltcontrol/data/entity/base_entity.dart';

abstract class BaseSyncEntity extends BaseEntity {
  DateTime? serverUpdateTime;

  int version = 0;

  BaseSyncEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    this.serverUpdateTime,
    this.version = 0,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      if (!bDb) 'serverUpdateTime': createDateTime?.toIso8601String(),
      'version': version,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    serverUpdateTime = parseDateTime(getMapValue(map, 'serverUpdateTime'));
    version = parseIntFromDynamic(getMapValue(map, 'version')) ?? 0;
  }
}
