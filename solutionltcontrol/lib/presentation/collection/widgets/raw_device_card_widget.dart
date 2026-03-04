import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/presentation/collection/pages/raw_data_fullscreen_page.dart';
import '../raw_data_monitor_view_model.dart';

class RawDeviceCardWidget extends StatelessWidget {
  final ICommManager device;
  final RawDataMonitorViewModel viewModel;

  const RawDeviceCardWidget({
    super.key,
    required this.device,
    required this.viewModel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isCollapsed = viewModel.isCardCollapsed(device.connectionId);
    final rawData = viewModel.getRawData(device.connectionId);
    final lang = context.read<DownloadLanguageProvider>();
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () => viewModel.toggleCard(device.connectionId),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.developer_board, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      device.getShowName(),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.fullscreen),
                    tooltip: lang.translate('table.fullscreen'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => RawDataFullscreenPage(
                              // 将 ViewModel 和 deviceId 传递给全屏页面
                              viewModel: viewModel,
                              deviceId: device.connectionId,
                              deviceName: device.getShowName()),
                        ),
                      );
                    },
                  ),
                  Icon(isCollapsed
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_up),
                ],
              ),
              if (!isCollapsed) ...[
                const Divider(height: 24),
                Container(
                  height: 150,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
                  ),
                  child: SingleChildScrollView(
                    reverse: true, // 自动滚动到底部
                    child: SizedBox(
                      width: double.infinity, // <-- 新增：强制宽度撑满父容器
                      child: SelectableText(
                        rawData,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace', // 使用等宽字体更易读
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
