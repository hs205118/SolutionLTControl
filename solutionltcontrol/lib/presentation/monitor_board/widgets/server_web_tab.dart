import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

class ServerWebMonitorTab extends StatefulWidget {
  const ServerWebMonitorTab({super.key});

  @override
  State<ServerWebMonitorTab> createState() => _ServerWebMonitorTabState();
}

class _ServerWebMonitorTabState extends State<ServerWebMonitorTab> {
  WebViewController? _controller;
  String? _url;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final token = context.watch<UserProvider>().token ?? '';
    final base = AppConfig.instance.urlServer.replaceFirst(RegExp(r'/$'), '');
    final nextUrl =
        '$base/api/dashboard/wpf?token=${Uri.encodeComponent(token)}';
    if (_url == nextUrl) return;
    _url = nextUrl;
    if (!kIsWeb) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..loadRequest(Uri.parse(nextUrl));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    if (!user.isLoggedIn || (user.token ?? '').isEmpty) {
      return const Center(child: Text('请先在个人中心登录后查看服务端监听看板'));
    }
    if (kIsWeb || _controller == null) {
      return Center(
        child: ElevatedButton.icon(
          onPressed: () =>
              launchUrl(Uri.parse(_url!), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.open_in_browser),
          label: const Text('打开服务端监听看板'),
        ),
      );
    }
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: '刷新',
                onPressed: () => _controller?.reload(),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Expanded(child: WebViewWidget(controller: _controller!)),
      ],
    );
  }
}
