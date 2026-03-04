import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';

/// 启用/禁用模拟设备的对话框
class EnableMockDeviceDialog extends StatefulWidget {
  final DownloadLanguageProvider languageProvider;
  final UserConfigProvider userConfigProvider;

  const EnableMockDeviceDialog({
    super.key,
    required this.languageProvider,
    required this.userConfigProvider,
  });

  @override
  State<EnableMockDeviceDialog> createState() => _EnableMockDeviceDialogState();
}

class _EnableMockDeviceDialogState extends State<EnableMockDeviceDialog> {
  bool _enableMockDevice = false;

  @override
  void initState() {
    super.initState();
    _loadMockDeviceState();
  }

  Future<void> _loadMockDeviceState() async {
    final enabled = await widget.userConfigProvider.getEnableMockDevice();
    setState(() {
      _enableMockDevice = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.languageProvider.translate('enable_mock_device')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 提示文本
          Padding(
            padding: const EdgeInsets.only(bottom: 16.0),
            child: Text(
              widget.languageProvider.translate('enable_mock_device_desc'),
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
          ),
          // 启用/禁用开关
          StatefulBuilder(
            builder: (context, setState) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.languageProvider.translate('common.status'),
                    style: const TextStyle(fontSize: 16),
                  ),
                  Switch(
                    value: _enableMockDevice,
                    onChanged: (bool value) {
                      setState(() {
                        _enableMockDevice = value;
                      });
                    },
                  ),
                ],
              );
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.languageProvider.translate('common.cancel')),
        ),
        TextButton(
          onPressed: () async {
            // 保存配置
            await widget.userConfigProvider
                .setEnableMockDevice(_enableMockDevice);
            if (context.mounted) {
              Navigator.pop(context);
            }
          },
          child: Text(widget.languageProvider.translate('common.confirm')),
        ),
      ],
    );
  }
}
