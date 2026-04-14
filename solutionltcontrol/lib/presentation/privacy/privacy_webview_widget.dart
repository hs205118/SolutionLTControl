import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/download_language_provider.dart';
import '../../core/utils/log.dart';

// 条件导入：仅在支持的平台上使用 WebView
import 'package:webview_flutter/webview_flutter.dart';

/// 隐私政策内容展示组件
/// Android/iOS/HarmonyOS: 使用 WebView 内嵌显示
/// Windows/其他: 使用 url_launcher 在外部浏览器打开
// 修改时间：2026-04-14  修改原因：引入 webview_flutter_ohos 适配，鸿蒙平台改为 WebView 内嵌显示
class PrivacyWebViewWidget extends StatefulWidget {
  final String url;

  const PrivacyWebViewWidget({
    super.key,
    required this.url,
  });

  @override
  State<PrivacyWebViewWidget> createState() => _PrivacyWebViewWidgetState();
}

class _PrivacyWebViewWidgetState extends State<PrivacyWebViewWidget> {
  late final bool _isWebViewSupported;
  bool _isLoading = true;
  String? _loadError;
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    final isOHOS = Platform.operatingSystem.toLowerCase() == 'ohos';
    // 修改时间：2026-04-14  修改原因：webview_flutter_ohos 已适配鸿蒙，加入 ohos 支持
    _isWebViewSupported = Platform.isAndroid || Platform.isIOS || isOHOS;

    if (_isWebViewSupported) {
      _initWebView();
    }
  }

  void _initWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) {
            setState(() {
              _isLoading = true;
              _loadError = null;
            });
          }
        },
        onPageFinished: (_) {
          if (mounted) {
            setState(() => _isLoading = false);
          }
        },
        onWebResourceError: (error) {
          Log.w('[PrivacyWebView] Web resource error: ${error.description}');
          if (mounted) {
            setState(() {
              _isLoading = false;
              _loadError = error.description;
            });
          }
        },
        onNavigationRequest: (request) {
          // 仅允许加载隐私政策页面及其资源，拦截导航到其他页面
          final uri = Uri.parse(request.url);
          final privacyUri = Uri.parse(widget.url);
          if (uri.host == privacyUri.host) {
            return NavigationDecision.navigate;
          }
          // 其他域名链接在外部浏览器打开
          launchUrl(uri, mode: LaunchMode.externalApplication);
          return NavigationDecision.prevent;
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<void> _openInBrowser() async {
    final uri = Uri.parse(widget.url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      Log.e('[PrivacyWebView] Failed to open URL in browser', error: e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();

    if (_isWebViewSupported && _controller != null) {
      return _buildWebView(lang);
    } else {
      return _buildFallback(lang);
    }
  }

  /// WebView 模式 (Android/iOS/HarmonyOS)
  Widget _buildWebView(DownloadLanguageProvider lang) {
    return Stack(
      children: [
        if (_loadError == null) WebViewWidget(controller: _controller!),
        if (_loadError != null) _buildErrorView(lang),
        if (_isLoading) const Center(child: CircularProgressIndicator()),
      ],
    );
  }

  /// WebView 加载失败时的错误视图
  Widget _buildErrorView(DownloadLanguageProvider lang) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              lang.translate('privacy.load_failed'),
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _loadError ?? '',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey[600],
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _loadError = null;
                      _isLoading = true;
                    });
                    _controller?.loadRequest(Uri.parse(widget.url));
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(lang.translate('common.retry')),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: _openInBrowser,
                  icon: const Icon(Icons.open_in_browser),
                  label: Text(lang.translate('privacy.open_in_browser')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 回退模式 (Windows/其他不支持WebView的平台)
  Widget _buildFallback(DownloadLanguageProvider lang) {
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 32),
          Icon(
            Icons.privacy_tip_outlined,
            size: 72,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              lang.translate('privacy.read_policy_hint'),
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 32),
          OutlinedButton.icon(
            onPressed: _openInBrowser,
            icon: const Icon(Icons.open_in_browser),
            label: Text(lang.translate('privacy.read_policy')),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 14,
              ),
              textStyle: const TextStyle(fontSize: 16),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
