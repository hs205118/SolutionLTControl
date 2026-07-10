import 'package:flutter/material.dart';

Future<T> runWithReportExportLoading<T>(
  BuildContext context,
  Future<T> Function() action,
) async {
  var dialogShown = false;
  // 先让 loading 完成一帧绘制，再开始查询/编码大数据。
  WidgetsBinding.instance.addPostFrameCallback((_) {});
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Flexible(child: Text('正在生成报告，请稍候…')),
          ],
        ),
      ),
    ),
  );
  dialogShown = true;
  await Future<void>.delayed(const Duration(milliseconds: 50));
  try {
    return await action();
  } finally {
    if (dialogShown && context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }
}
