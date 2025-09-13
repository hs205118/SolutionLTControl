import 'package:drift/drift.dart';
import 'data_base_packet_entity.dart';

@DataClassName('DataInspectionPacketEntity')
class DataInspectionPacketEntity extends DataBasePacketEntity {
  @override
  String get tableName => 'DataInspectionPacket';

  TextColumn get dataInspectionRecordUId => text()();
}
