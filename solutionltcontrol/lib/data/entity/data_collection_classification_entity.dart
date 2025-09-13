import 'package:drift/drift.dart';
import 'data_base_classification_entity.dart';

@DataClassName('DataCollectionClassificationEntity')
class DataCollectionClassificationEntity extends DataBaseClassificationEntity {
  @override
  String get tableName => 'DataCollectionClassification';
}
