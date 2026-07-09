import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_storage_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import '../device_monitor_view_model.dart';
import '../utils/display_utils.dart';
import 'realtime_data_widget.dart';
import 'chart_widget.dart';
import 'data_table_widget.dart';

class DeviceCardWidget extends StatelessWidget {
  final MergedDeviceGroupData device;
  final DeviceMonitorViewModel viewModel;
  final Animation<double> pulseAnimation;

  const DeviceCardWidget({
    super.key,
    required this.device,
    required this.viewModel,
    required this.pulseAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isExpanded = viewModel.isDeviceExpanded(device.deviceGroupId);
    final isCardCollapsed = viewModel.isCardCollapsed(device.deviceGroupId);
    final vLast = device.latestData;

    if (vLast == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.surface.withValues(alpha: 0.4),
            (theme.brightness == Brightness.dark
                    ? scheme.surfaceContainerHighest
                    : scheme.secondaryContainer)
                .withValues(alpha: 0.2),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // 卡片标题行
          _buildCardHeader(context, vLast, isCardCollapsed),

          // ═══════════════════════════════════════════════════════════════════════════
          // 卡片内容 - 支持折叠
          // ═══════════════════════════════════════════════════════════════════════════
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: isCardCollapsed ? 0 : null,
            child: isCardCollapsed
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      // 实时数据 - 传递第一个原始组数据
                      RealtimeDataWidget(device: device.originalGroups.first),

                      // 历史数据表格 - 始终显示，不需要展开
                      DataTableWidget(device: device.originalGroups.first),

                      // ═══════════════════════════════════════════════════════════════
                      // 【历史曲线展开/收起按钮】
                      // ═══════════════════════════════════════════════════════════════
                      // 这个按钮控制下方历史曲线区域的展开/收起状态
                      // 点击后会调用 viewModel.toggleDeviceExpansion(device.deviceGroupId)
                      // isExpanded 状态存储在 DeviceMonitorViewModel._expandedDevices 中
                      _buildExpandButton(context, isExpanded),

                      // ═══════════════════════════════════════════════════════════════
                      // 【历史曲线显示区域】- 曲线数据流程说明
                      // ═══════════════════════════════════════════════════════════════
                      //
                      // 【数据流向】:
                      // 1. MergedDeviceGroupData (本widget的device参数)
                      //    - 这是一个合并后的设备组，按 deviceId 合并
                      //    - 包含多个 originalGroups (类型为 List<DeviceGroupData>)
                      //
                      // 2. device.originalGroups
                      //    - 每个 DeviceGroupData 按 deviceGroupId 分组
                      //    - deviceGroupId = connectionId + mtypeCode (设备连接ID + 主类型)
                      //    - 例如: "BLE_ABC123" + "4" = "BLE_ABC1234"
                      //
                      // 3. DeviceGroupData 结构:
                      //    - deviceGroupId: String (分组唯一标识)
                      //    - data: List<ParsedData> (该组的所有解析数据)
                      //    - latestData: ParsedData? (最新的一条数据)
                      //    - statistics: DataStatistics (统计信息: 最大/最小/平均值等)
                      //
                      // 4. ParsedData 结构 (每条数据):
                      //    - connectionId: 蓝牙连接ID
                      //    - mtypeCode: 主类型代码 (如 4=声级计)
                      //    - dtypeCode: 子类型代码 (如 17=dBA, 18=dBC)
                      //    - value: double (测量值)
                      //    - unitName: String (单位名称)
                      //    - timestamp: DateTime (时间戳)
                      //    - deviceGroupId: connectionId + mtypeCode
                      //    - lineGroupId: connectionId + mtypeCode + dtypeCode (曲线分组ID)
                      //
                      // 【曲线绘制流程】:
                      // 1. 遍历 device.originalGroups，每个 group 创建一个 ChartWidget
                      // 2. ChartWidget 接收 DeviceGroupData 和 viewModel
                      // 3. ChartWidget 内部使用 CustomPaint + InteractiveLineChartPainter 绘制
                      // 4. InteractiveLineChartPainter 读取 group.data (List<ParsedData>) 绘制曲线
                      // 5. 每个数据点的 X 轴 = 时间戳, Y 轴 = value
                      //
                      // 【当前问题】:
                      // - 目前按 deviceGroupId (connectionId + mtypeCode) 分组
                      // - 这意味着同一设备的不同 dtypeCode 数据会画在同一张图上
                      // - 如果需要每条曲线独立显示，应该按 lineGroupId 分组
                      //   (lineGroupId = connectionId + mtypeCode + dtypeCode)
                      //
                      // 【如何修改】:
                      // - DeviceGroupData 中已添加 getLineGroups() 方法
                      // - 可以将 group 替换为 group.getLineGroups().values
                      // - 这样每个 LineGroupData 就是一条独立的曲线
                      //
                      // ═══════════════════════════════════════════════════════════════
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        height: isExpanded ? null : 0,
                        child: isExpanded
                            ? Column(
                                // ═══════════════════════════════════════════════════════════
                                // 【基于 lineGroupId 绘制曲线】
                                // 遍历 device.lineGroups，每个 lineGroup 对应一条独立的曲线
                                // lineGroupId = deviceId + mtypeCode + dtypeCode
                                // 这样每条曲线只包含相同 dtypeCode 的数据点
                                // 【新曲线显示在顶部】：使用 reversed 倒序显示
                                // ═══════════════════════════════════════════════════════════
                                children: device.lineGroups.values
                                    .toList()
                                    .reversed // 倒序，使新创建的曲线显示在顶部
                                    .map((lineGroup) {
                                  // lineGroup: LineGroupData
                                  // lineGroup.data: List<ParsedData> - 该曲线的所有数据点
                                  // lineGroup.unitName: 曲线的单位名称 (如 "dBA")
                                  // lineGroup.stats: 该曲线的统计信息
                                  return ChartWidgetForLineGroup(
                                    lineGroup: lineGroup, // 传入 LineGroupData
                                    viewModel: viewModel, // 传入 ViewModel 用于状态管理
                                  );
                                }).toList(),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardHeader(
    BuildContext context,
    ParsedData vLast,
    bool isCardCollapsed,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isWindowsDesktop =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    final showCollapsedRealtime = isWindowsDesktop && isCardCollapsed;
    final realtimeColor = showCollapsedRealtime
        ? getAlarmColor(
            vLast.dValue,
            context
                .watch<ConfigStorageProvider>()
                .getAlarmConfig(vLast.mtypeCode),
            scheme,
          )
        : scheme.primary;
    final realtimeText = showCollapsedRealtime
        ? '${formatValue(vLast.dValue, vLast.nDecimalPlaces)} ${formatUnitMaterial(vLast.unitName, vLast.material)}'
            .trim()
        : '';

    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: pulseAnimation,
            builder: (context, child) {
              final dotColor = scheme.tertiary;
              return Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: dotColor.withValues(alpha: 0.5),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                transform: Matrix4.identity()..scale(pulseAnimation.value),
              );
            },
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: showCollapsedRealtime ? 3 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vLast.deviceName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  vLast.material,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (showCollapsedRealtime) ...[
            const SizedBox(width: 12),
            Expanded(
              flex: 4,
              child: Center(
                child: _DesktopCollapsedRealtimeValue(
                  valueText: realtimeText,
                  color: realtimeColor,
                ),
              ),
            ),
          ],
          IconButton(
            onPressed: () => viewModel.toggleCard(device.deviceGroupId),
            icon: AnimatedRotation(
              turns: isCardCollapsed ? -0.5 : 0,
              duration: const Duration(milliseconds: 300),
              child: Icon(Icons.expand_less, color: scheme.primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpandButton(BuildContext context, bool isExpanded) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    return InkWell(
      onTap: () => viewModel.toggleDeviceExpansion(device.deviceGroupId),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: theme.dividerColor)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              isExpanded
                  ? lang.translate('device_card.collapse_chart')
                  : lang.translate('device_card.view_chart'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: isExpanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 300),
              child: Icon(Icons.expand_more, color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopCollapsedRealtimeValue extends StatelessWidget {
  final String valueText;
  final Color color;

  const _DesktopCollapsedRealtimeValue({
    required this.valueText,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: valueText,
      child: Text(
        valueText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: theme.textTheme.headlineSmall?.copyWith(
          color: color,
          fontSize: 30,
          fontWeight: FontWeight.w800,
          height: 1.05,
        ),
      ),
    );
  }
}
