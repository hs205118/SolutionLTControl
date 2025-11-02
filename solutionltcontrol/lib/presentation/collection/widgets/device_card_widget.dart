import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/models/parsed_data.dart';
import '../../../services/data/data_processor.dart';
import '../device_monitor_view_model.dart';
import 'realtime_data_widget.dart';
import 'chart_widget.dart';
import 'data_table_widget.dart';

class DeviceCardWidget extends StatelessWidget {
  final DeviceGroupData device;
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
    final vLast = device.data.last;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            // ignore: deprecated_member_use
            scheme.surface.withOpacity(0.4),
            (theme.brightness == Brightness.dark
                    ? scheme.surfaceVariant
                    : scheme.secondaryContainer)
                .withOpacity(0.2),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.dividerColor.withOpacity(0.6)),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // 卡片标题行
          _buildCardHeader(context, vLast, isCardCollapsed),

          // 卡片内容 - 支持折叠
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: isCardCollapsed ? 0 : null,
            child: isCardCollapsed
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      // 实时数据
                      RealtimeDataWidget(device: device),

                      // 展开/收起详情按钮
                      _buildExpandButton(context, isExpanded),

                      // 展开内容（图表和表格）
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        height: isExpanded ? null : 0,
                        child: isExpanded
                            ? Column(
                                children: [
                                  ChartWidget(
                                    device: device,
                                    viewModel: viewModel,
                                  ),
                                  DataTableWidget(device: device),
                                ],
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

    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: pulseAnimation,
            builder: (context, child) {
              final ok = true;
              // ignore: dead_code
              final dotColor = ok ? scheme.tertiary : scheme.error;
              return Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: dotColor.withOpacity(0.5),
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
                  ? lang.translate('device_card.collapse_details')
                  : lang.translate('device_card.view_details'),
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
