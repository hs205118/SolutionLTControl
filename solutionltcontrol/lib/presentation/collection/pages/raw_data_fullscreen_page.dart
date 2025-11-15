import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/presentation/collection/raw_data_monitor_view_model.dart';

class RawDataFullscreenPage extends StatelessWidget {
  final RawDataMonitorViewModel viewModel;
  final String deviceId;
  final String deviceName;

  const RawDataFullscreenPage({
    super.key,
    required this.viewModel,
    required this.deviceId,
    required this.deviceName,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('原始数据 - $deviceName'),
        elevation: 1,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        // 使用 ChangeNotifierProvider.value 来监听已存在的 ViewModel
        child: ChangeNotifierProvider.value(
          value: viewModel,
          child: Consumer<RawDataMonitorViewModel>(
            builder: (context, vm, child) {
              final rawData = vm.getRawData(deviceId);
              return Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  border: Border.all(color: theme.dividerColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  reverse: true,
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
              );
            },
          ),
        ),
      ),
    );
  }
}
