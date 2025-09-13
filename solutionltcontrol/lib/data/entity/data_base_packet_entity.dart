import 'package:drift/drift.dart';
import 'base_entity.dart';

class DataBasePacketEntity extends BaseEntity {
  IntColumn get mtCode => integer()();
  TextColumn get mtName => text()();
  IntColumn get uniteCode => integer()();
  TextColumn get uniteName => text()();
  IntColumn get decimalPlaces => integer()();
  RealColumn get value => real()();
}
