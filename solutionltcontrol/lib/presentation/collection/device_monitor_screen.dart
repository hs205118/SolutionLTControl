import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import '../../../../services/data/data_processor.dart';
import 'device_monitor_view_model.dart';
import 'widgets/device_card_widget.dart';

class DeviceMonitorScreen extends StatefulWidget {
  final dynamic multi; // 如果需要传递 multi manager

  const DeviceMonitorScreen({super.key, this.multi});

  @override
  _DeviceMonitorScreenState createState() => _DeviceMonitorScreenState();
}

class _DeviceMonitorScreenState extends State<DeviceMonitorScreen>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Widget _buildStatusBar(
    BuildContext context,
    DeviceMonitorViewModel viewModel,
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
            lang.translate('device_monitor.title'),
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
    DeviceMonitorViewModel viewModel,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = context.watch<DownloadLanguageProvider>();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: ElevatedButton(
        onPressed: viewModel.toggleAllCards,
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              viewModel.allCardsCollapsed
                  ? Icons.expand_more
                  : Icons.expand_less,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              viewModel.allCardsCollapsed
                  ? lang.translate('device_monitor.expand_all')
                  : lang.translate('device_monitor.collapse_all'),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();

    return ChangeNotifierProvider(
      create: (context) =>
          DeviceMonitorViewModel(context.read<SimpleDataProcessor>()),
      child: Consumer<DeviceMonitorViewModel>(
        builder: (context, viewModel, child) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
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
                : Stack(
                    children: [
                      // 背景装饰
                      Positioned(
                        top: -150,
                        left: -100,
                        child: Container(
                          width: 400,
                          height: 400,
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              colors: [
                                scheme.primary.withValues(alpha: 0.08),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -150,
                        right: -100,
                        child: Container(
                          width: 400,
                          height: 400,
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              colors: [
                                scheme.tertiary.withOpacity(0.08),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 主体内容
                      Column(
                        children: [
                          _buildStatusBar(context, viewModel),
                          Expanded(
                            child: ListView.builder(
                              itemCount: viewModel.deviceList.length,
                              itemBuilder: (context, index) => DeviceCardWidget(
                                device: viewModel.deviceList[index],
                                viewModel: viewModel,
                                pulseAnimation: _pulseAnimation,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}
