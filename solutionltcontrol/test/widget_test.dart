import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('UploadResponseId preserves table name when serializing', () {
    const json = {
      'UId': 'abc',
      'Version': 2,
      'TableName': 'DataCollectionRecord'
    };

    final parsed = UploadResponseId.fromJson(json);

    expect(parsed.uId, 'abc');
    expect(parsed.version, 2);
    expect(parsed.tableName, 'DataCollectionRecord');
    expect(parsed.toJson(), json);
  });

  test('UploadResponse parses table-aware sync result examples', () {
    const json = {
      'Success': true,
      'Message': 'OK',
      'TotalCount': 2,
      'SuccessRecordUIds': [
        {
          'UId': 'record-1',
          'Version': 3,
          'TableName': 'DataCollectionRecord',
        }
      ],
      'FailedRecordUIds': [
        {
          'UId': 'record-2',
          'Version': 4,
          'TableName': 'DataInspectionRecord',
        }
      ],
    };

    // 测试例子：删除记录同步依赖 TableName，避免只按 recordUid 标记导致跨表误标。
    final parsed = UploadResponse.fromJson(json);

    expect(parsed.success, isTrue);
    expect(parsed.totalCount, 2);
    expect(parsed.successRecordUIds.single.tableName, 'DataCollectionRecord');
    expect(parsed.failedRecordUIds.single.tableName, 'DataInspectionRecord');
    expect(parsed.successCount, 1);
    expect(parsed.failedCount, 1);
    expect(parsed.hasFailures, isTrue);
  });

  test('Windows hides inspection collection but shows enabled reports',
      () async {
    SharedPreferences.setMockInitialValues({});
    final config = UserConfigProvider();

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await config.updateUserState('tester', true);
    expect(config.getCanUseDataInspectionFeatures(), isTrue);
    expect(config.getShowDataInspectionFeatures(), isTrue);
    expect(config.getShowDataInspectionReportFeatures(), isTrue);
    expect(await config.getEnableInspection(), isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(config.getCanUseDataInspectionFeatures(), isFalse);
    expect(config.getShowDataInspectionFeatures(), isFalse);
    // 修改时间：2026-07-12  修改原因：锁定电脑端“不支持巡检采集、但支持查看已启用的巡检报告”的业务边界。
    expect(config.getShowDataInspectionReportFeatures(), isTrue);
    expect(await config.getEnableInspection(), isFalse);

    await config.setEnableDataInspection(false);
    expect(config.getShowDataInspectionReportFeatures(), isFalse);

    await config.updateUserState(null, false);
    expect(config.getShowDataInspectionReportFeatures(), isFalse);
  });

  test('Monitor board local configs exclude remote synced configs by default',
      () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final database = AppDatabase()
      ..dbName =
          'monitor_board_local_scope_test_${DateTime.now().microsecondsSinceEpoch}.db';

    await database.upsertMonitorBoardLocalRelayConfig({
      'id': 'device-a-local',
      'name': '设备A本地采集',
      'createdAt': '2026-07-06T10:00:00',
      'userCode': 'user-1',
      'deviceScope': 'local',
    });
    await database.upsertMonitorBoardLocalRelayConfig({
      'id': 'device-a-remote',
      'name': '设备A同步配置',
      'createdAt': '2026-07-06T11:00:00',
      'userCode': 'user-1',
      'deviceScope': 'remote',
    });

    // 测试例子：设备A同步到服务器的配置在设备B本地库里可作为远程缓存存在，
    // 但默认“本地采集”查询只能看到本机创建的 local 配置。
    final localRows =
        await database.getMonitorBoardLocalRelayConfigs(userCode: 'user-1');
    final remoteRows = await database.getMonitorBoardLocalRelayConfigs(
      userCode: 'user-1',
      deviceScope: 'remote',
    );

    expect(localRows.map((row) => row['id']), ['device-a-local']);
    expect(remoteRows.map((row) => row['id']), ['device-a-remote']);
  });

  test('Purging a user removes only that user local collection cache',
      () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final database = AppDatabase()
      ..dbName =
          'logout_user_cache_test_${DateTime.now().microsecondsSinceEpoch}.db';

    Future<void> insertCollection(String suffix, String? userCode) async {
      final configId = 'config-$suffix';
      final reportId = 'report-$suffix';
      await database.upsertMonitorBoardLocalRelayConfig({
        'id': configId,
        'name': '本地采集-$suffix',
        'createdAt': '2026-07-11T10:00:00',
        'userCode': userCode,
        'deviceScope': 'local',
      });
      await database.insertMonitorBoardLocalRelayReport({
        'id': reportId,
        'configId': configId,
        'reportName': '报告-$suffix',
        'createdAt': '2026-07-11T10:01:00',
      });
      await database.insertMonitorBoardLocalRelayPacket({
        'id': 'packet-$suffix',
        'configId': configId,
        'reportId': reportId,
        'rawPayloadHex': '1008010203040506070809',
        'measuredAt': '2026-07-11T10:01:01',
      });
    }

    await insertCollection('user-a', 'user-a');
    await insertCollection('user-b', 'user-b');
    await insertCollection('anonymous', null);

    // 修改时间：2026-07-11  修改原因：覆盖多账号共用同一手机数据库的
    // 退出场景，验证只删除当前用户 A，不删除用户 B 和未登录数据。
    await database.purgeUserData('user-a');

    final db = await database.database;
    for (final entry in {
      'MonitorBoardLocalRelayConfig': 'config-user-a',
      'MonitorBoardLocalRelayReport': 'report-user-a',
      'MonitorBoardLocalRelayPacket': 'packet-user-a',
    }.entries) {
      expect(
        await db.query(entry.key, where: 'id = ?', whereArgs: [entry.value]),
        isEmpty,
      );
    }
    expect(
      await db.query('MonitorBoardLocalRelayConfig',
          where: 'id = ?', whereArgs: ['config-user-b']),
      isNotEmpty,
    );
    expect(
      await db.query('MonitorBoardLocalRelayReport',
          where: 'id = ?', whereArgs: ['report-user-b']),
      isNotEmpty,
    );
    expect(
      await db.query('MonitorBoardLocalRelayPacket',
          where: 'id = ?', whereArgs: ['packet-user-b']),
      isNotEmpty,
    );
    expect(
      await db.query('MonitorBoardLocalRelayConfig',
          where: 'id = ?', whereArgs: ['config-anonymous']),
      isNotEmpty,
    );
    expect(
      await db.query('MonitorBoardLocalRelayReport',
          where: 'id = ?', whereArgs: ['report-anonymous']),
      isNotEmpty,
    );
    expect(
      await db.query('MonitorBoardLocalRelayPacket',
          where: 'id = ?', whereArgs: ['packet-anonymous']),
      isNotEmpty,
    );
  });
}
