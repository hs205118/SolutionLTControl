import 'package:drift/drift.dart';
import 'base_entity.dart';

@DataClassName('DataInspectionRecordEntity')
class DataInspectionRecordEntity extends BaseEntity {
  @override
  String get tableName => 'DataInspectionRecord';

  TextColumn get dataInsepectionClassificationUid => text()();
  BlobColumn get photo => blob().nullable()();
  DateTimeColumn get inspectionTime => dateTime()();
  TextColumn get location => text().nullable()();
  TextColumn get inspecetionPerson => text().nullable()();
  TextColumn get inspecetionName => text().nullable()();
  TextColumn get inspecetionMark => text().nullable()();
}
