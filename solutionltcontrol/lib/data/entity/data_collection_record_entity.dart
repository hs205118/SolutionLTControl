import 'package:drift/drift.dart';
import 'base_entity.dart';

@DataClassName('DataCollectionRecord')
class DataCollectionRecordEntity extends BaseEntity {
  TextColumn get dataCollectionClassificationUId => text()();
}
