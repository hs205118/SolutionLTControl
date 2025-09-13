import 'package:drift/drift.dart';
import 'data_base_packet_entity.dart';

@DataClassName('DataCollectionPacketEntity')
class DataCollectionPacketEntity extends DataBasePacketEntity {
  TextColumn get dataCollectionRecordUId => text()();
}
