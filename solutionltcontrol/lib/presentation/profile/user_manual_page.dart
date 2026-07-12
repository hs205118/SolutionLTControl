import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import '../../config/download_language_provider.dart';
import '../../config/user_config_provider.dart';
import '../privacy/privacy_webview_widget.dart';

/// Displays the server-hosted user manual in the language selected in the app.
class UserManualPage extends StatelessWidget {
  const UserManualPage({super.key});

  static Uri _manualUri(BuildContext context) {
    final languageCode = context.read<UserConfigProvider>().getLanguageCode();
    return Uri.parse('${AppConfig.instance.urlServer}/help/user/').replace(
      queryParameters: {'lang': languageCode},
    );
  }

  static Future<void> open(BuildContext context) async {
    final isOhos = Platform.operatingSystem.toLowerCase() == 'ohos';
    if (Platform.isAndroid || Platform.isIOS || isOhos) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const UserManualPage()),
      );
      return;
    }
    await launchUrl(
      _manualUri(context),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageProvider = context.watch<DownloadLanguageProvider>();
    final manualUri = _manualUri(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(languageProvider.translate('user_manual')),
      ),
      body: PrivacyWebViewWidget(url: manualUri.toString()),
    );
  }
}
