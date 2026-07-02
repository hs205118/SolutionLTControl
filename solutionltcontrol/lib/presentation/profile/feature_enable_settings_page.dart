import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';

class FeatureEnableSettingsPage extends StatelessWidget {
  const FeatureEnableSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<UserConfigProvider>();
    final running = context.watch<RunningSectionProvider>();
    final lang = context.watch<DownloadLanguageProvider>();
    final canUseDataInspection = config.getCanUseDataInspectionFeatures();

    return Scaffold(
      appBar: AppBar(title: Text(lang.translate('feature_enable.title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildFeatureSwitch(
            icon: Icons.bluetooth_connected,
            color: Colors.teal,
            title: lang.translate('mb.local_connection'),
            subtitle: lang.translate('feature_enable.local_collection_desc'),
            value: config.getEnableLocalMonitorDevices(),
            onChanged: (value) =>
                _setLocalMonitorDevices(context, config, value),
          ),
          const SizedBox(height: 12),
          _buildFeatureSwitch(
            icon: Icons.cloud_sync,
            color: Colors.indigo,
            title: lang.translate('mb.server_connection'),
            subtitle: lang.translate('feature_enable.remote_collection_desc'),
            value: config.getEnableServerMonitorDevices(),
            onChanged: (value) =>
                _setServerMonitorDevices(context, config, value),
          ),
          const SizedBox(height: 12),
          _buildFeatureSwitch(
            icon: Icons.speed,
            color: Colors.orange,
            title: lang.translate('lite_collection'),
            subtitle: lang.translate('feature_enable.lite_collection_desc'),
            value: config.getUseLiteMode(),
            onChanged: (value) => _setLiteMode(context, config, lang, value),
          ),
          if (canUseDataInspection) ...[
            const SizedBox(height: 12),
            _buildFeatureSwitch(
              icon: Icons.assignment_turned_in,
              color: Colors.green,
              title: lang.translate('inspection'),
              subtitle:
                  lang.translate('feature_enable.inspection_collection_desc'),
              value: config.getEnableDataInspection(),
              onChanged: (value) =>
                  _setDataInspection(context, config, running, value),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeatureSwitch({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Card(
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        value: value,
        onChanged: onChanged,
      ),
    );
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
        _showMessage(
            context,
            lang.translate(
                'feature_enable.inspection_in_progress_cannot_close_di'));
        return;
      }
      if (!config.getEnableLocalMonitorDevices() &&
          !config.getEnableServerMonitorDevices() &&
          !config.getUseLiteMode()) {
        _showMessage(
            context, lang.translate('feature_enable.must_keep_one_enabled'));
        return;
      }
    }
    await config.setEnableDataInspection(value);
  }

  Future<void> _setServerMonitorDevices(
    BuildContext context,
    UserConfigProvider config,
    bool value,
  ) async {
    if (!value &&
        !config.getEnableLocalMonitorDevices() &&
        !_getEffectiveDataInspectionEnabled(config) &&
        !config.getUseLiteMode()) {
      final lang = context.read<DownloadLanguageProvider>();
      _showMessage(
          context, lang.translate('feature_enable.must_keep_one_enabled'));
      return;
    }
    if (value) {
      await config.setEnableMonitorBoardGroup(true);
    }
    await config.setEnableServerMonitorDevices(value);
  }

  Future<void> _setLocalMonitorDevices(
    BuildContext context,
    UserConfigProvider config,
    bool value,
  ) async {
    if (!value &&
        !config.getEnableServerMonitorDevices() &&
        !_getEffectiveDataInspectionEnabled(config) &&
        !config.getUseLiteMode()) {
      final lang = context.read<DownloadLanguageProvider>();
      _showMessage(
          context, lang.translate('feature_enable.must_keep_one_enabled'));
      return;
    }
    if (value) {
      await config.setEnableMonitorBoardGroup(true);
    }
    await config.setEnableLocalMonitorDevices(value);
  }

  Future<void> _setLiteMode(
    BuildContext context,
    UserConfigProvider config,
    DownloadLanguageProvider lang,
    bool value,
  ) async {
    if (!value) {
      final multi = context.read<MultiCommManager>();
      if (_hasBlockingLiteCollection(multi)) {
        _showMessage(
            context, lang.translate('update_before_disconect_devices'));
        return;
      }
      if (!config.getEnableLocalMonitorDevices() &&
          !config.getEnableServerMonitorDevices() &&
          !_getEffectiveDataInspectionEnabled(config)) {
        _showMessage(
            context, lang.translate('feature_enable.must_keep_one_enabled'));
        return;
      }
    }
    await config.setUseLiteMode(value);
  }

  bool _hasBlockingLiteCollection(MultiCommManager multi) {
    return multi.managers.any((manager) {
      if (manager.usage != CommManagerUsage.liteCollection) {
        return false;
      }
      final hasConnection = manager.status == CommStatus.connected;
      final isCollecting = manager.recvStatus == CommDataRecvStatus.recving ||
          (manager.activeRawDataCollectionRecordId?.isNotEmpty == true);
      return hasConnection || isCollecting;
    });
  }

  bool _getEffectiveDataInspectionEnabled(UserConfigProvider config) {
    return config.getCanUseDataInspectionFeatures() &&
        config.getEnableDataInspection();
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
