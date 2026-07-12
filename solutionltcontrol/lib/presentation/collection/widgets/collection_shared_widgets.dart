import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/data/models/device_type.dart';

class CollectionConnectEntry extends StatelessWidget {
  final bool hasConfigs;
  final VoidCallback onConnect;

  const CollectionConnectEntry({
    super.key,
    required this.hasConfigs,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    if (!hasConfigs) {
      return Center(child: _ConnectButton(onPressed: onConnect));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: _ConnectButton(onPressed: onConnect),
      ),
    );
  }
}

class CollectionDeviceActions extends StatelessWidget {
  final ICommManager? manager;
  final bool connected;
  final bool receiving;
  final bool hasActiveMeasurement;
  final bool resumeLabel;
  final VoidCallback onConnect;
  final VoidCallback? onDisconnect;
  final VoidCallback? onStartOrResume;
  final VoidCallback? onStop;
  final VoidCallback? onFinish;
  final bool showDisconnectedStatusIcon;

  const CollectionDeviceActions({
    super.key,
    required this.manager,
    required this.connected,
    required this.receiving,
    required this.hasActiveMeasurement,
    required this.resumeLabel,
    required this.onConnect,
    this.onDisconnect,
    this.onStartOrResume,
    this.onStop,
    this.onFinish,
    this.showDisconnectedStatusIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final disconnectedByRemote =
        manager?.status == CommStatus.disconnectByRemote;
    if (disconnectedByRemote && hasActiveMeasurement) {
      // 设备端主动断开时操作必须收敛为“重新连接、结束”两项。
      // 重新连接由调用页面打开设备选择页，不能直接重启旧 manager。
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: onConnect,
            icon: const Icon(Icons.bluetooth_searching),
            label: Text(lang.translate('mb.local.reconnect')),
          ),
          if (hasActiveMeasurement)
            OutlinedButton.icon(
              onPressed: onFinish,
              icon: const Icon(Icons.stop_circle_outlined),
              label: Text(lang.translate('mb.local.finish_receiving')),
            ),
        ],
      );
    }
    final widgets = <Widget>[
      if (manager != null && (connected || showDisconnectedStatusIcon))
        CollectionBtStatusIcon(manager: manager!),
      if (manager == null || !connected)
        FilledButton.icon(
          onPressed: onConnect,
          icon:
              Icon(Platform.isWindows ? Icons.usb : Icons.bluetooth_searching),
          label: Text(lang.translate('mb.local.connect_device')),
        )
      else ...[
        OutlinedButton.icon(
          onPressed: onDisconnect,
          icon: const Icon(Icons.link_off, color: Colors.red),
          label: Text(
            lang.translate('mb.local.disconnect'),
            style: const TextStyle(color: Colors.red),
          ),
        ),
        if (receiving)
          OutlinedButton.icon(
            onPressed: onStop,
            icon: const Icon(Icons.pause),
            label: Text(lang.translate('mb.local.pause_receiving')),
          )
        else
          OutlinedButton.icon(
            onPressed: onStartOrResume,
            icon: const Icon(Icons.play_arrow),
            label: Text(
              resumeLabel
                  ? lang.translate('mb.local.resume_receiving')
                  : lang.translate('mb.local.start_receiving'),
            ),
          ),
      ],
      // 修改时间：2026-07-10  修改原因：蓝牙可能在采集中被设备端主动断开；
      // “结束检测”属于测量会话操作，不应依赖当前连接状态，否则重连失败时用户无法结束并保存/放弃本次检测。
      if (hasActiveMeasurement)
        OutlinedButton.icon(
          onPressed: onFinish,
          icon: const Icon(Icons.stop_circle_outlined),
          label: Text(lang.translate('mb.local.finish_receiving')),
        ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: widgets,
    );
  }
}

class CollectionDeviceFooter extends StatelessWidget {
  final String? deviceName;

  const CollectionDeviceFooter({super.key, required this.deviceName});

  @override
  Widget build(BuildContext context) {
    final text = (deviceName ?? '').trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}

class CollectionBtStatusIcon extends StatelessWidget {
  final ICommManager manager;

  const CollectionBtStatusIcon({super.key, required this.manager});

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    Color color;
    IconData icon;
    switch (manager.status) {
      case CommStatus.connected:
        color = Colors.green;
        icon = _isSerial ? Icons.usb : Icons.bluetooth_connected;
        break;
      case CommStatus.disconnectByRemote:
        color = Colors.red;
        icon = _isSerial ? Icons.usb_off : Icons.bluetooth_disabled;
        break;
      case CommStatus.disconnectedAfterConnected:
        color = Colors.orange;
        icon = _isSerial ? Icons.usb_off : Icons.bluetooth_disabled;
        break;
    }
    final channelName = lang.translate(
      _isSerial ? 'mb.local.serial' : 'mb.local.bluetooth',
    );
    return Tooltip(
      message: '$channelName: ${_statusText(manager.status, lang)}',
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 2),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }

  String _statusText(CommStatus status, DownloadLanguageProvider lang) {
    switch (status) {
      case CommStatus.connected:
        return lang.translate('status.connected');
      case CommStatus.disconnectByRemote:
        return lang.translate('status.disconnected_by_remote');
      case CommStatus.disconnectedAfterConnected:
        return lang.translate('status.disconnected');
    }
  }

  bool get _isSerial => manager.getDeviceType() == DeviceType.serial;
}

class _ConnectButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _ConnectButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(Platform.isWindows ? Icons.usb : Icons.bluetooth_searching),
      label: Text(lang.translate('mb.local.connect_device')),
    );
  }
}
