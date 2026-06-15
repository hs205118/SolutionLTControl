import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';

class FeatureEnableSettingsPage extends StatelessWidget {
  const FeatureEnableSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<UserConfigProvider>();
    final running = context.watch<RunningSectionProvider>();
    final lang = context.watch<DownloadLanguageProvider>();

    return Scaffold(
      appBar: AppBar(title: Text(lang.translate('feature_enable.title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSection(
            title: lang.translate('feature_enable.collection_inspection'),
            subtitle: lang.translate('feature_enable.collection_inspection_desc'),
            value: config.getEnableCollectionInspectionGroup(),
            onChanged: (value) => _setCollectionInspectionGroup(
              context,
              config,
              running,
              value,
            ),
            children: [
              _buildSwitchTile(
                title: lang.translate('feature_enable.data_collection'),
                subtitle: lang.translate('feature_enable.data_collection_desc'),
                value: config.getEnableDataCollection(),
                enabled: config.getEnableCollectionInspectionGroup(),
                onChanged: (value) =>
                    _setDataCollection(context, config, value),
              ),
              _buildSwitchTile(
                title: lang.translate('feature_enable.data_inspection'),
                subtitle: lang.translate('feature_enable.data_inspection_desc'),
                value: config.getEnableDataInspection(),
                enabled: config.getEnableCollectionInspectionGroup(),
                onChanged: (value) => _setDataInspection(
                  context,
                  config,
                  running,
                  value,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSection(
            title: lang.translate('feature_enable.monitor_board'),
            subtitle: lang.translate('feature_enable.monitor_board_desc'),
            value: config.getEnableMonitorBoardGroup(),
            onChanged: (value) => _setMonitorBoardGroup(context, config, value),
            children: [
              _buildSwitchTile(
                title: lang.translate('feature_enable.server_devices'),
                subtitle: lang.translate('feature_enable.server_devices_desc'),
                value: config.getEnableServerMonitorDevices(),
                enabled: config.getEnableMonitorBoardGroup(),
                onChanged: (value) =>
                    _setServerMonitorDevices(context, config, value),
              ),
              _buildSwitchTile(
                title: lang.translate('feature_enable.local_devices'),
                subtitle: lang.translate('feature_enable.local_devices_desc'),
                value: config.getEnableLocalMonitorDevices(),
                enabled: config.getEnableMonitorBoardGroup(),
                onChanged: (value) =>
                    _setLocalMonitorDevices(context, config, value),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: SwitchListTile(
              title: Text(lang.translate('use_lite_mode')),
              subtitle: Text(lang.translate('feature_enable.lite_mode_desc')),
              value: config.getUseLiteMode(),
              onChanged: (value) => _setLiteMode(
                context,
                config,
                running,
                lang,
                value,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required List<Widget> children,
  }) {
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            title: Text(title),
            subtitle: Text(subtitle),
            value: value,
            onChanged: onChanged,
          ),
          const Divider(height: 1),
          ...children,
        ],
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required bool enabled,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      value: enabled && value,
      onChanged: enabled ? onChanged : null,
      contentPadding: const EdgeInsets.only(left: 32, right: 16),
    );
  }

  Future<void> _setCollectionInspectionGroup(
    BuildContext context,
    UserConfigProvider config,
    RunningSectionProvider running,
    bool value,
  ) async {
    if (!value) {
      final lang = context.read<DownloadLanguageProvider>();
      if (running.getIsInspection() == true) {
        _showMessage(context, lang.translate('feature_enable.inspection_in_progress_cannot_close'));
        return;
      }
      if (!config.getEnableMonitorBoardGroup() && !config.getUseLiteMode()) {
        _showMessage(context, lang.translate('feature_enable.must_keep_one_enabled'));
        return;
      }
    }
    if (value &&
        !config.getEnableDataCollection() &&
        !config.getEnableDataInspection()) {
      await config.setEnableDataCollection(true);
    }
    await config.setEnableCollectionInspectionGroup(value);
  }

  Future<void> _setDataCollection(
    BuildContext context,
    UserConfigProvider config,
    bool value,
  ) async {
    if (!value && !config.getEnableDataInspection()) {
      final lang = context.read<DownloadLanguageProvider>();
      _showMessage(context, lang.translate('feature_enable.collection_or_inspection_must_keep'));
      return;
    }
    await config.setEnableDataCollection(value);
  }

  Future<void> _setDataInspection(
    BuildContext context,
    UserConfigProvider config,
    RunningSectionProvider running,
    bool value,
  ) async {
    if (!value) {
      final lang = context.read<DownloadLanguageProvider>();
      if (running.getIsInspection() == true) {
        _showMessage(context, lang.translate('feature_enable.inspection_in_progress_cannot_close_di'));
        return;
      }
      if (!config.getEnableDataCollection()) {
        _showMessage(context, lang.translate('feature_enable.collection_or_inspection_must_keep'));
        return;
      }
    }
    await config.setEnableDataInspection(value);
  }

  Future<void> _setMonitorBoardGroup(
    BuildContext context,
    UserConfigProvider config,
    bool value,
  ) async {
    if (!value &&
        !config.getEnableCollectionInspectionGroup() &&
        !config.getUseLiteMode()) {
      final lang = context.read<DownloadLanguageProvider>();
      _showMessage(context, lang.translate('feature_enable.must_keep_one_enabled'));
      return;
    }
    if (value &&
        !config.getEnableServerMonitorDevices() &&
        !config.getEnableLocalMonitorDevices()) {
      await config.setEnableLocalMonitorDevices(true);
    }
    await config.setEnableMonitorBoardGroup(value);
  }

  Future<void> _setServerMonitorDevices(
    BuildContext context,
    UserConfigProvider config,
    bool value,
  ) async {
    if (!value && !config.getEnableLocalMonitorDevices()) {
      final lang = context.read<DownloadLanguageProvider>();
      _showMessage(context, lang.translate('feature_enable.mb_server_or_local_must_keep'));
      return;
    }
    await config.setEnableServerMonitorDevices(value);
  }

  Future<void> _setLocalMonitorDevices(
    BuildContext context,
    UserConfigProvider config,
    bool value,
  ) async {
    if (!value && !config.getEnableServerMonitorDevices()) {
      final lang = context.read<DownloadLanguageProvider>();
      _showMessage(context, lang.translate('feature_enable.mb_server_or_local_must_keep'));
      return;
    }
    await config.setEnableLocalMonitorDevices(value);
  }

  Future<void> _setLiteMode(
    BuildContext context,
    UserConfigProvider config,
    RunningSectionProvider running,
    DownloadLanguageProvider lang,
    bool value,
  ) async {
    if (!value) {
      if (running.hasConnectedDevices == true) {
        _showMessage(
            context, lang.translate('update_before_disconect_devices'));
        return;
      }
      if (!config.getEnableCollectionInspectionGroup() &&
          !config.getEnableMonitorBoardGroup()) {
        _showMessage(context, lang.translate('feature_enable.must_keep_one_enabled'));
        return;
      }
    }
    await config.setUseLiteMode(value);
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
