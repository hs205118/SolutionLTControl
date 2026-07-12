import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';

void main() {
  test('desktop layout defaults, persists custom grid, and clamps font size',
      () async {
    SharedPreferences.setMockInitialValues({});
    final config = UserConfigProvider();
    await config.initialize();

    expect(config.getUseAutomaticDesktopGrid(), isTrue);
    expect(
      config.getDesktopRealtimeFontSize(),
      UserConfigProvider.defaultDesktopRealtimeFontSize,
    );

    // 修改时间：2026-07-12  修改原因：覆盖个人中心行列与字号设置的本地持久化和安全边界。
    await config.setDesktopGridCustom(rows: 2, columns: 3);
    await config.setDesktopRealtimeFontSize(500);
    expect(config.getDesktopGridRows(), 2);
    expect(config.getDesktopGridColumns(), 3);
    expect(
      config.getDesktopRealtimeFontSize(),
      UserConfigProvider.maxDesktopRealtimeFontSize,
    );

    final restored = UserConfigProvider();
    await restored.initialize();
    expect(restored.getDesktopGridRows(), 2);
    expect(restored.getDesktopGridColumns(), 3);
    expect(
      restored.getDesktopRealtimeFontSize(),
      UserConfigProvider.maxDesktopRealtimeFontSize,
    );

    await restored.setDesktopGridAutomatic();
    expect(restored.getUseAutomaticDesktopGrid(), isTrue);
  });
}
