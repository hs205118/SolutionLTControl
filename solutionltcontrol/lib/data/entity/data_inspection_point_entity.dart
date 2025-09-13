import 'package:drift/drift.dart';
import 'base_entity.dart';

@DataClassName('DataInspectionPointEntity')
class DataInspectionPointEntity extends BaseEntity {
  @override
  String get tableName => 'DataInspectionPoint';

  TextColumn get dataInspectionRecordUId => text()();
  TextColumn get pointName => text()();
  TextColumn get pointMark => text().nullable()();
  IntColumn get pointOrder => integer().withDefault(const Constant(0))();
}
