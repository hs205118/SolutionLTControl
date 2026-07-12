import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/core/utils/platform_utils.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/collection_shared_widgets.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';
import 'raw_data_monitor_view_model.dart';
import 'widgets/adaptive_device_grid.dart';
import 'widgets/raw_device_card_widget.dart';

class RawDataMonitorScreen extends StatefulWidget {
  final VoidCallback onConnectDevice;

  const RawDataMonitorScreen({
    super.key,
    required this.onConnectDevice,
  });

  @override
  State<RawDataMonitorScreen> createState() => _RawDataMonitorScreenState();
}

class _RawDataMonitorScreenState extends State<RawDataMonitorScreen> {
  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) =>
          RawDataMonitorViewModel(context.read<SimpleDataProcessor>()),
      child: Consumer<RawDataMonitorViewModel>(
        builder: (context, viewModel, child) {
          final theme = Theme.of(context);

          final devices = viewModel.deviceList;
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: devices.isEmpty
                ? CollectionConnectEntry(
                    hasConfigs: false,
                    onConnect: widget.onConnectDevice,
                  )
                : Column(
                    children: [
                      CollectionConnectEntry(
                        hasConfigs: true,
                        onConnect: widget.onConnectDevice,
                      ),
                      Expanded(
                        child: isDesktopGridPlatform
                            ? AdaptiveDeviceGrid<LiteCollectionDeviceEntry>(
                                items: devices,
                                storageKey: 'lite_collection',
                                keyOf: (entry) => entry.deviceId,
                                cardBuilder: (context, entry, index) =>
                                    RawDeviceCardWidget(
                                  entry: entry,
                                  viewModel: viewModel,
                                  onConnectDevice: widget.onConnectDevice,
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
                                itemCount: devices.length,
                                itemBuilder: (context, index) =>
                                    RawDeviceCardWidget(
                                  entry: devices[index],
                                  viewModel: viewModel,
                                  onConnectDevice: widget.onConnectDevice,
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
