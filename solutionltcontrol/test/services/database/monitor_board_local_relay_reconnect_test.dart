import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('New realtime packet requeues a previously synced active report',
      () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final database = AppDatabase()
      ..dbName =
          'local_reconnect_sync_test_${DateTime.now().microsecondsSinceEpoch}.db';

    await database.upsertMonitorBoardLocalRelayConfig({
      'id': 'reconnect-device',
      'name': '重连设备',
      'createdAt': '2026-07-16T10:00:00',
      'deviceScope': 'local',
    });
    await database.insertMonitorBoardLocalRelayReport({
      'id': 'active-report',
      'configId': 'reconnect-device',
      'reportName': '活动报告',
      'syncStatus': 'synced',
      'createdAt': '2026-07-16T10:00:00',
    });

    // 修改时间：2026-07-16  修改原因：复现蓝牙被动断开前一轮数据已同步、
    // 重连后同一报告收到新包的场景；同步任务必须能再次查到父报告和新包。
    await database.insertMonitorBoardLocalRelayPacketForRealtimeSync({
      'id': 'packet-after-reconnect',
      'configId': 'reconnect-device',
      'reportId': 'active-report',
      'rawPayloadHex': '1008010203040506070809',
      'measuredAt': '2026-07-16T10:01:00',
      'syncStatus': 'pending',
    });

    final reports = await database
        .getPendingMonitorBoardLocalRelayReports('reconnect-device');
    final packets = await database
        .getPendingMonitorBoardLocalRelayReportPackets('active-report');
    expect(reports.map((row) => row['id']), contains('active-report'));
    expect(packets.map((row) => row['id']), contains('packet-after-reconnect'));
  });
}
