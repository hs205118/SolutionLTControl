import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';

void main() {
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

  test('Data inspection features are hidden on Windows', () async {
    SharedPreferences.setMockInitialValues({});
    final config = UserConfigProvider();

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await config.updateUserState('tester', true);
    expect(config.getCanUseDataInspectionFeatures(), isTrue);
    expect(config.getShowDataInspectionFeatures(), isTrue);
    expect(await config.getEnableInspection(), isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(config.getCanUseDataInspectionFeatures(), isFalse);
    expect(config.getShowDataInspectionFeatures(), isFalse);
    expect(await config.getEnableInspection(), isFalse);
  });
}
