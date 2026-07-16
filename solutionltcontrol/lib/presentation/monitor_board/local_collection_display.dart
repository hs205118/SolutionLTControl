import 'package:solutionltcontrol/config/download_config_provider.dart';

class LocalCollectionDisplayLabels {
  final String unitName;
  final String material;

  const LocalCollectionDisplayLabels({
    required this.unitName,
    required this.material,
  });
}

// 修改时间：2026-07-15  修改原因：本地采集数据库只保存设备码和单位码，
// 页面恢复数据时需集中从当前配置包解析单位、材料，并过滤 U{单位码} 材料占位，
// 避免实时卡片、历史曲线和放大页各自使用不同的兜底规则。
LocalCollectionDisplayLabels resolveLocalCollectionDisplayLabels(
  DownloadConfigProvider configProvider, {
  required int deviceCode,
  required int unitCode,
  required String currentUnitName,
  required String currentMaterial,
}) {
  final generatedUnitName = unitCode == 0 ? '' : 'U$unitCode';
  final trimmedUnitName = currentUnitName.trim();
  final trimmedMaterial = currentMaterial.trim();
  final unitName = configProvider.getUniteName(
    deviceCode,
    unitCode,
    trimmedUnitName.isEmpty ? generatedUnitName : trimmedUnitName,
  );
  final materialFallback = trimmedMaterial.isEmpty ||
          trimmedMaterial.toUpperCase() == generatedUnitName.toUpperCase()
      ? ''
      : trimmedMaterial;
  final material = configProvider.getMaterialName(
    deviceCode,
    unitCode,
    materialFallback,
  );
  return LocalCollectionDisplayLabels(
    unitName: unitName,
    material: material,
  );
}
