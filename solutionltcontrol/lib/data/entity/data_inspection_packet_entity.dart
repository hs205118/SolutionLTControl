import 'package:drift/drift.dart';
import 'data_base_packet_entity.dart';

@DataClassName('DataInspectionPacket')
class DataInspectionPacketEntity extends DataBasePacketEntity {
  TextColumn get dataInspectionRecordUId => text()();
}
