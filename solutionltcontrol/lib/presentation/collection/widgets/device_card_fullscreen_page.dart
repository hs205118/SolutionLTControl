import 'package:flutter/material.dart';

class DeviceCardFullscreenPage extends StatelessWidget {
  final WidgetBuilder cardBuilder;

  const DeviceCardFullscreenPage({
    super.key,
    required this.cardBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final isChinese = Localizations.localeOf(context).languageCode == 'zh';
    return Scaffold(
      appBar: AppBar(
        title: Text(isChinese ? '设备详情' : 'Device details'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: cardBuilder(context),
          ),
        ),
      ),
    );
  }
}
