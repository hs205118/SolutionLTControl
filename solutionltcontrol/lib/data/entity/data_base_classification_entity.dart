import 'package:drift/drift.dart';
import 'base_entity.dart';

class DataBaseClassificationEntity extends BaseEntity {
  IntColumn get userId => integer()();
  TextColumn get parentUId => text().nullable()();
  TextColumn get name => text()();
  IntColumn get order => integer().withDefault(const Constant(0))();
}
