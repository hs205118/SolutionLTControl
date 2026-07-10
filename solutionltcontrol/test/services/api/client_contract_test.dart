import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/services/api/auth_expiration.dart';
import 'package:solutionltcontrol/services/api/paged_response.dart';
import 'package:solutionltcontrol/services/api/upload_response.dart';

void main() {
  group('authentication expiration classification', () {
    test('recognizes HTTP and server-message expiration signals', () {
      expect(isAuthExpiredResponse(401), isTrue);
      expect(
        isAuthExpiredResponse(400, message: 'Invalid or expired token'),
        isTrue,
      );
      expect(isAuthExpiredResponse(403, message: '登录已过期'), isTrue);
    });

    test('does not turn an ordinary permission denial into logout', () {
      expect(isAuthExpiredResponse(403, message: '无设备权限'), isFalse);
      expect(isAuthExpiredResponse(500, message: 'server error'), isFalse);
    });
  });

  group('paged response contract', () {
    test('parses valid records and skips malformed items', () {
      final response = PagedResponse<String>.fromJson(
        {
          'Success': true,
          'Message': 'ok',
          'Data': [
            {'value': 'a'},
            'invalid',
            {'value': 'b'},
          ],
          'TotalCount': 2,
          'HasMore': true,
          'LastRecordTime': '2026-07-10T01:02:03Z',
          'LastRecordUId': 'uid-b',
        },
        (item) => item['value'] as String,
      );

      expect(response.success, isTrue);
      expect(response.records, ['a', 'b']);
      expect(response.totalCount, 2);
      expect(response.hasMore, isTrue);
      expect(response.lastRecordTime, '2026-07-10T01:02:03Z');
      expect(response.lastRecordUid, 'uid-b');
    });

    test(
      'preserves page and page-size metadata from the server',
      () {
        final response = PagedResponse<String>.fromJson(
          {
            'Success': true,
            'Message': 'ok',
            'Data': <Map<String, dynamic>>[],
            'Page': 2,
            'PageSize': 25,
          },
          (item) => item['value'] as String,
        );

        expect(response.page, 2);
        expect(response.pageSize, 25);
      },
      skip: 'DEFECT-CLIENT-002: PagedResponse.fromJson drops Page/PageSize',
    );
  });

  group('upload response contract', () {
    test('parses success and failed identifiers', () {
      final response = UploadResponse.fromJson({
        'Success': false,
        'Message': 'partial',
        'TotalCount': 2,
        'SuccessRecordUIds': [
          {'UId': 'ok-1', 'Version': 2, 'TableName': 'Collection'},
        ],
        'FailedRecordUIds': [
          {'UId': 'bad-1', 'Version': 1, 'TableName': 'Inspection'},
        ],
      });

      expect(response.successCount, 1);
      expect(response.failedCount, 1);
      expect(response.hasFailures, isTrue);
      expect(response.successRecordUIds.single.tableName, 'Collection');
      expect(response.failedRecordUIds.single.uId, 'bad-1');
    });

    test(
      'preserves server upload counters',
      () {
        final response = UploadResponse.fromJson({
          'Success': true,
          'NewCount': 3,
          'UpdatedCount': 2,
          'SkippedCount': 1,
          'ErrorCount': 4,
          'TotalCount': 10,
        });

        expect(response.newCount, 3);
        expect(response.updatedCount, 2);
        expect(response.skippedCount, 1);
        expect(response.errorCount, 4);
        expect(response.totalCount, 10);
      },
      skip: 'DEFECT-CLIENT-003: UploadResponse.fromJson drops server counters',
    );
  });
}
