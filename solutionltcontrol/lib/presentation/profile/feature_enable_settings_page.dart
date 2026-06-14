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
      appBar: AppBar(title: const Text('启用设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSection(
            title: '采集巡检',
            subtitle: '关闭后，扫描连接、数据采集、数据巡检、数据报告页签都不显示。启用后会自动关闭精简模式。',
            value: config.getEnableCollectionInspectionGroup(),
            onChanged: (value) => _setCollectionInspectionGroup(
              context,
              config,
              running,
              value,
            ),
            children: [
              _buildSwitchTile(
                title: '数据采集',
                subtitle: '关闭后，数据采集页签不显示，数据报告中的采集也不显示。',
                value: config.getEnableDataCollection(),
                enabled: config.getEnableCollectionInspectionGroup(),
                onChanged: (value) =>
                    _setDataCollection(context, config, value),
              ),
              _buildSwitchTile(
                title: '数据巡检',
                subtitle: '关闭后，数据巡检页签不显示，数据报告中的巡检也不显示。巡检相关内容只有登录后才会显示。',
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
            title: '监听看板',
            subtitle: '关闭后，监听看板页签不显示。',
            value: config.getEnableMonitorBoardGroup(),
            onChanged: (value) => _setMonitorBoardGroup(context, config, value),
            children: [
              _buildSwitchTile(
                title: '服务器设备',
                subtitle: '关闭后，服务端设备相关页签不显示。服务器相关内容只有登录后才会显示。',
                value: config.getEnableServerMonitorDevices(),
                enabled: config.getEnableMonitorBoardGroup(),
                onChanged: (value) =>
                    _setServerMonitorDevices(context, config, value),
              ),
              _buildSwitchTile(
                title: '本地设备',
                subtitle: '关闭后，本地连接页签不显示。',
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
              subtitle: const Text('启用后会自动关闭采集巡检；关闭后需要保留采集巡检、监听看板、精简模式至少一个。'),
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
      if (running.getIsInspection() == true) {
        _showMessage(context, '正在巡检中，不能关闭采集巡检。');
        return;
      }
      if (!config.getEnableMonitorBoardGroup() && !config.getUseLiteMode()) {
        _showMessage(context, '采集巡检、监听看板、精简模式必须至少启用一个。');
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
      _showMessage(context, '采集巡检启用时，数据采集和数据巡检必须至少启用一个。');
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
      if (running.getIsInspection() == true) {
        _showMessage(context, '正在巡检中，不能关闭数据巡检。');
        return;
      }
      if (!config.getEnableDataCollection()) {
        _showMessage(context, '采集巡检启用时，数据采集和数据巡检必须至少启用一个。');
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
      _showMessage(context, '采集巡检、监听看板、精简模式必须至少启用一个。');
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
      _showMessage(context, '监听看板启用时，服务器设备和本地设备必须至少启用一个。');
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
      _showMessage(context, '监听看板启用时，服务器设备和本地设备必须至少启用一个。');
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
        _showMessage(context, '采集巡检、监听看板、精简模式必须至少启用一个。');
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
