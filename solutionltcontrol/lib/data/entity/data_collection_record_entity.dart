import 'package:drift/drift.dart';
import 'base_entity.dart';

@DataClassName('DataCollectionRecordEntity')
class DataCollectionRecordEntity extends BaseEntity {
  TextColumn get dataCollectionClassificationUId => text()();
}
