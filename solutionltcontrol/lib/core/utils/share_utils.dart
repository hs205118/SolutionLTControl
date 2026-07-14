// iOS/iPad 分享工具
// 在 iPad 上，UIActivityViewController 必须通过 popover 呈现，
// 需要提供 sharePositionOrigin 作为锚点，否则抛出 PlatformException。
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

class ShareUtils {
  /// 根据文件扩展名推断 MIME type。
  /// iOS 的 UIActivityViewController 用 mimeType 映射 UTType，
  /// UTType 不匹配时微信等 app 的 Share Extension 不会出现在列表里。
  static String _mimeType(String path) {
    final ext = path.split('.').last.toLowerCase();
    switch (ext) {
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'doc':
        return 'application/msword';
      case 'pdf':
        return 'application/pdf';
      case 'csv':
        return 'text/csv';
      case 'txt':
        return 'text/plain';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      default:
        return 'application/octet-stream';
    }
  }

  /// 分享文件，自动处理：
  /// 1. iPad 上的 popover 锚点（sharePositionOrigin）
  /// 2. XFile mimeType 缺失 → iOS UTType 无法识别 → 微信等不出现
  ///
  /// [context]  当前 BuildContext，用于获取触发按钮的屏幕位置（iPad popover 锚点）。
  /// [files]    要分享的文件列表（无需手动设置 mimeType）。
  /// [subject]  分享标题。
  /// [text]     分享附加文本（iOS 上不传，避免微信 Extension 被过滤）。
  static Future<void> shareXFiles(
    BuildContext context,
    List<XFile> files, {
    String? subject,
    String? text,
  }) async {
    Rect? sharePositionOrigin;

    if (Platform.isIOS) {
      // iPad 需要 popover 锚点（sharePositionOrigin）。
      //
      // ❌ 不能用 context.findRenderObject()：调用方传入的 context 是 State 级别的，
      //    返回的是整个页面的 RenderBox（{{0,0},{1366,1024}}）。
      //    把全屏 rect 传给 UIActivityViewController.sourceRect 时，
      //    UIKit 会将 popover 压缩到屏幕顶部一条，只显示文件预览头，
      //    app 图标区域完全不可见。
      //
      // ✅ 用屏幕中心点（1×1 rect）作为锚点：popover 居中弹出，
      //    有足够空间显示完整的 UIActivityViewController（含 app 列表）。
      Size screenSize = const Size(1366, 1024); // iPad 默认值
      try {
        screenSize = MediaQuery.of(context).size;
      } catch (_) {}
      sharePositionOrigin = Rect.fromCenter(
        center: Offset(screenSize.width / 2, screenSize.height / 2),
        width: 1.0,
        height: 1.0,
      );
    }

    // 补全 mimeType：调用方通常只传路径（XFile(path)），没有 mimeType。
    // iOS 需要正确的 mimeType 才能映射到对应 UTType，
    // 否则 UIActivityViewController 无法匹配微信等 app 的 Extension。
    final typedFiles = files
        .map((f) => XFile(f.path, mimeType: f.mimeType ?? _mimeType(f.path)))
        .toList();

    // share_plus 7.x 的 shareXFiles() 实际会调用 shareFilesWithResult()，
    // 并等待目标应用回传分享结果。微信的分享扩展在部分 Android/iOS 版本
    // 不会可靠回传该结果，导致此 Future 长时间不结束，表现为分享后无法回到程序。
    //
    // 文件分享不需要依赖第三方应用的结果，因此使用非结果接口：系统分享面板和
    // 微信分享行为保持不变，同时应用能立即解除等待并正常恢复。
    // ignore: deprecated_member_use
    await Share.shareFiles(
      typedFiles.map((file) => file.path).toList(),
      mimeTypes: typedFiles.map((file) => file.mimeType!).toList(),
      subject: subject,
      // iOS: 同时传 text + 文件会在 activityItems 里加入 NSString，
      // 微信 Extension 不声明支持 NSString，导致被系统过滤不显示。
      text: Platform.isIOS ? null : text,
      sharePositionOrigin: sharePositionOrigin,
    );
  }
}
