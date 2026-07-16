import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/data/repositories/settings_config.dart';
import 'package:solutionltcontrol/presentation/monitor_board/local_collection_display.dart';

void main() {
  test('数据库恢复的 U25 会替换为配置包单位和材料名称', () {
    final configProvider = DownloadConfigProvider()
      ..currentSettingsConfigData = SettingsConfig(
        version: '1',
        deviceList: [
          DeviceConfig(
            deviceCode: 3,
            deviceName: '测量设备',
            listUnit: [
              UnitConfig(
                unitCode: 25,
                unitName: 'mm',
                material: '钢板',
              ),
            ],
          ),
        ],
      );

    // 修改时间：2026-07-15  修改原因：覆盖本地历史恢复后 U25 被误作
    // 单位和材料的回归场景，确保历史曲线使用当前配置包的真实名称。
    final labels = resolveLocalCollectionDisplayLabels(
      configProvider,
      deviceCode: 3,
      unitCode: 25,
      currentUnitName: 'U25',
      currentMaterial: 'U25',
    );

    expect(labels.unitName, 'mm');
    expect(labels.material, '钢板');
  });

  test('配置缺失时 U25 只作为单位占位而不会作为材料', () {
    final configProvider = DownloadConfigProvider()
      ..currentSettingsConfigData = SettingsConfig(
        version: '1',
        deviceList: const [],
      );

    final labels = resolveLocalCollectionDisplayLabels(
      configProvider,
      deviceCode: 3,
      unitCode: 25,
      currentUnitName: 'U25',
      currentMaterial: 'U25',
    );

    expect(labels.unitName, 'U25');
    expect(labels.material, isEmpty);
  });
}
