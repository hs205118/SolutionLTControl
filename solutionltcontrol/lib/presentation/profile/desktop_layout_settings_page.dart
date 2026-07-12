import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/download_language_provider.dart';
import '../../config/user_config_provider.dart';

/// 电脑端采集页的统一布局与实时值显示设置。
class DesktopLayoutSettingsPage extends StatelessWidget {
  const DesktopLayoutSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<UserConfigProvider>();
    final lang = context.watch<DownloadLanguageProvider>();
    final automatic = config.getUseAutomaticDesktopGrid();
    final rows = automatic ? 1 : config.getDesktopGridRows();
    final columns = automatic ? 2 : config.getDesktopGridColumns();
    final fontSize = config.getDesktopRealtimeFontSize();

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('layout_settings.title')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.translate('layout_settings.collection_layout'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    lang.translate('layout_settings.layout_description'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment<bool>(
                        value: true,
                        icon: const Icon(Icons.auto_awesome),
                        label: Text(lang.translate('layout_settings.auto')),
                      ),
                      ButtonSegment<bool>(
                        value: false,
                        icon: const Icon(Icons.grid_view_rounded),
                        label: Text(lang.translate('layout_settings.custom')),
                      ),
                    ],
                    selected: {automatic},
                    onSelectionChanged: (selection) {
                      // 修改时间：2026-07-12  修改原因：从自动首次切到自定义时提供常用的 1行2列，用户仍可继续调整。
                      if (selection.first) {
                        config.setDesktopGridAutomatic();
                      } else {
                        config.setDesktopGridCustom(
                            rows: rows, columns: columns);
                      }
                    },
                  ),
                  if (!automatic) ...[
                    const SizedBox(height: 20),
                    _CountSetting(
                      label: lang.translate('layout_settings.rows'),
                      value: rows,
                      onChanged: (value) => config.setDesktopGridCustom(
                        rows: value,
                        columns: columns,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _CountSetting(
                      label: lang.translate('layout_settings.columns'),
                      value: columns,
                      onChanged: (value) => config.setDesktopGridCustom(
                        rows: rows,
                        columns: value,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      lang.translate(
                        'layout_settings.current_grid',
                        {
                          'rows': rows,
                          'columns': columns,
                          'count': rows * columns,
                        },
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.translate('layout_settings.realtime_font_size'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    lang.translate('layout_settings.font_description'),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        tooltip: lang.translate('layout_settings.decrease'),
                        onPressed: fontSize <=
                                UserConfigProvider.minDesktopRealtimeFontSize
                            ? null
                            : () => config.setDesktopRealtimeFontSize(
                                  fontSize - 4,
                                ),
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 112,
                        child: Text(
                          '$fontSize px',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: lang.translate('layout_settings.increase'),
                        onPressed: fontSize >=
                                UserConfigProvider.maxDesktopRealtimeFontSize
                            ? null
                            : () => config.setDesktopRealtimeFontSize(
                                  fontSize + 4,
                                ),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: fontSize ==
                              UserConfigProvider.defaultDesktopRealtimeFontSize
                          ? null
                          : () => config.setDesktopRealtimeFontSize(
                                UserConfigProvider
                                    .defaultDesktopRealtimeFontSize,
                              ),
                      child: Text(
                        lang.translate('layout_settings.reset_default'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountSetting extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  const _CountSetting({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        DropdownButton<int>(
          value: value,
          items: [
            for (var count = 1; count <= 4; count++)
              DropdownMenuItem(value: count, child: Text('$count')),
          ],
          onChanged: (newValue) {
            if (newValue != null) onChanged(newValue);
          },
        ),
      ],
    );
  }
}
