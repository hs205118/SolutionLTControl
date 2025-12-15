import 'package:solutionltcontrol/data/entity/base_entity.dart';

abstract class BaseSyncEntity extends BaseEntity {
  int version = 0;

  BaseSyncEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    this.version = 0,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'version': version,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    version = parseIntFromDynamic(getMapValue(map, 'version')) ?? 0;
  }
}
