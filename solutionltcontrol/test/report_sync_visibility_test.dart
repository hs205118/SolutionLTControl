import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/presentation/report/report_sync_visibility.dart';

void main() {
  group('report sync button visibility', () {
    test('hides the sync action before login', () {
      expect(
        shouldShowReportSyncButton(
          isLoggedIn: false,
          supportsServerSync: true,
        ),
        isFalse,
      );
    });

    test('shows the sync action after login when the report supports sync', () {
      expect(
        shouldShowReportSyncButton(
          isLoggedIn: true,
          supportsServerSync: true,
        ),
        isTrue,
      );
    });

    test('keeps the sync action hidden for unsupported reports', () {
      expect(
        shouldShowReportSyncButton(
          isLoggedIn: true,
          supportsServerSync: false,
        ),
        isFalse,
      );
    });
  });
}
