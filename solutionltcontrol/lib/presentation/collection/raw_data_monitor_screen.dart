import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';
import 'raw_data_monitor_view_model.dart';
import 'widgets/raw_device_card_widget.dart';

class RawDataMonitorScreen extends StatefulWidget {
  const RawDataMonitorScreen({super.key});

  @override
  State<RawDataMonitorScreen> createState() => _RawDataMonitorScreenState();
}

class _RawDataMonitorScreenState extends State<RawDataMonitorScreen> {
  Widget _buildStatusBar(
    BuildContext context,
    RawDataMonitorViewModel viewModel,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            lang.translate('raw_data_monitor.title'), // 新的多语言键
            style: theme.textTheme.titleMedium?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          _buildToggleAllButton(context, viewModel),
        ],
      ),
    );
  }

  Widget _buildToggleAllButton(
    BuildContext context,
    RawDataMonitorViewModel viewModel,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    return ElevatedButton.icon(
      onPressed: viewModel.toggleAllCards,
      style: ElevatedButton.styleFrom(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        elevation: 2,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: Icon(
        viewModel.allCardsCollapsed ? Icons.expand_more : Icons.expand_less,
        size: 20,
      ),
      label: Text(
        viewModel.allCardsCollapsed
            ? lang.translate('device_monitor.expand_all')
            : lang.translate('device_monitor.collapse_all'),
        style:
            theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ChangeNotifierProvider(
      create: (context) =>
          RawDataMonitorViewModel(context.read<SimpleDataProcessor>()),
      child: Consumer<RawDataMonitorViewModel>(
        builder: (context, viewModel, child) {
          final theme = Theme.of(context);
          // 判断是否有多个子设备
          final hasMultipleSubDevices = viewModel.deviceList.length > 1;

          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: AppBar(
              title: Text(lang.translate('device_monitor.title')),
              //backgroundColor: theme.scaffoldBackgroundColor,
              elevation: 0,
              actions: [
                // 只有在有多个子设备时才显示展开/折叠按钮
                if (hasMultipleSubDevices)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextButton.icon(
                      onPressed: viewModel.toggleAllCards,
                      icon: Icon(
                        viewModel.allCardsCollapsed
                            ? Icons.unfold_more
                            : Icons.unfold_less,
                        size: 20,
                      ),
                      label: Text(
                        viewModel.allCardsCollapsed
                            ? lang.translate('device_monitor.expand_all')
                            : lang.translate('device_monitor.collapse_all'),
                        style: const TextStyle(fontSize: 13),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            body: viewModel.deviceList.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inbox_outlined,
                            size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text(
                          lang.translate('device_monitor.no_data'),
                          style:
                              TextStyle(fontSize: 16, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      _buildStatusBar(context, viewModel),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: viewModel.deviceList.length,
                          itemBuilder: (context, index) => RawDeviceCardWidget(
                            device: viewModel.deviceList[index],
                            viewModel: viewModel,
                          ),
                        ),
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}
