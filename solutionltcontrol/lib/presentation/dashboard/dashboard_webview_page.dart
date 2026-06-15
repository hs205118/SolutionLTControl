import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

class DashboardWebviewPage extends StatefulWidget {
  const DashboardWebviewPage({super.key});

  @override
  State<DashboardWebviewPage> createState() => _DashboardWebviewPageState();
}

class _DashboardWebviewPageState extends State<DashboardWebviewPage> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    final dashboardUrl = '${AppConfig.instance.urlServer}/api/dashboard/board';
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(dashboardUrl));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('dashboard.title')),
        actions: [
          IconButton(
            onPressed: () => _controller.reload(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
