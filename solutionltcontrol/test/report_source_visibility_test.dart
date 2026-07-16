import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/presentation/report/report_source_visibility.dart';

void main() {
  test('server/local source tabs require both login and sync', () {
    expect(
      shouldShowReportSourceTabs(isLoggedIn: true, syncEnabled: true),
      isTrue,
    );
    expect(
      shouldShowReportSourceTabs(isLoggedIn: false, syncEnabled: true),
      isFalse,
    );
    expect(
      shouldShowReportSourceTabs(isLoggedIn: true, syncEnabled: false),
      isFalse,
    );
  });
}
