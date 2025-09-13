import 'package:drift/drift.dart';
import 'base_entity.dart';

@DataClassName('DataCollectionRecordEntity')
class DataCollectionRecordEntity extends BaseEntity {
  @override
  String get tableName => 'DataCollectionRecord';

  TextColumn get dataCollectionClassificationUId => text()();
}
