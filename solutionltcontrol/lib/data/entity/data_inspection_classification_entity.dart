import 'package:drift/drift.dart';
import 'data_base_classification_entity.dart';

@DataClassName('DataInspectionClassificationEntity')
class DataInspectionClassificationEntity extends DataBaseClassificationEntity {
  @override
  String get tableName => 'DataInspectionClassification';
}
