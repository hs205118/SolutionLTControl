import 'package:flutter/material.dart';

class DeviceCardFullscreenPage extends StatelessWidget {
  final WidgetBuilder cardBuilder;
  final Listenable? refreshListenable;

  const DeviceCardFullscreenPage({
    super.key,
    required this.cardBuilder,
    this.refreshListenable,
  });

  @override
  Widget build(BuildContext context) {
    final isChinese = Localizations.localeOf(context).languageCode == 'zh';
    return Scaffold(
      appBar: AppBar(
        title: Text(isChinese ? '设备详情' : 'Device details'),
      ),
      body: SafeArea(
        // 修改时间：2026-07-12  修改原因：全屏页不再只构建一次，原采集网格数据更新时通过 Listenable 触发卡片重建，保证实时值、统计和表格继续刷新。
        child: ListenableBuilder(
          listenable: refreshListenable ?? const _NeverChangedListenable(),
          builder: (context, _) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: cardBuilder(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _NeverChangedListenable implements Listenable {
  const _NeverChangedListenable();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
