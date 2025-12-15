import 'package:solutionltcontrol/data/entity/base_sync_entity.dart';

// 基础数据包实体类
abstract class DataBasePacketEntity extends BaseSyncEntity {
  int? decimalPlaces;
  double? value;

  DataBasePacketEntity({
    super.uid,
    super.createDateTime,
    super.updateDateTime,
    super.isDeleted,
    super.version,
    this.decimalPlaces,
    this.value,
  });

  @override
  Map<String, dynamic> toMap(bool bDb) {
    return {
      ...super.toMap(bDb),
      'decimalPlaces': decimalPlaces,
      'value': value,
    };
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    super.fromMap(map);
    decimalPlaces = getMapValue(map, 'decimalPlaces');
    final rawValue = getMapValue(map, 'value');
    value = rawValue?.toDouble();
  }
}
