import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app.dart';
import '../../config/app_config.dart';
import '../../config/download_language_provider.dart';
import '../../config/user_config_provider.dart';
import '../../core/utils/log.dart';
import 'privacy_webview_widget.dart';

/// Privacy agreement page shown before the user can enter the main app.
/// The user must read and agree to the privacy policy before continuing.
class PrivacyAgreementPage extends StatefulWidget {
  final String serverPrivacyVersion;

  const PrivacyAgreementPage({
    super.key,
    required this.serverPrivacyVersion,
  });

  @override
  State<PrivacyAgreementPage> createState() => _PrivacyAgreementPageState();
}

class _PrivacyAgreementPageState extends State<PrivacyAgreementPage> {
  bool _agreed = false;

  void _onExit() {
    // 修改时间：2026-05-15  修改原因：修改退出按钮功能为直接关闭程序
    exit(0);
  }

  Future<void> _onContinue() async {
    if (!_agreed) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'privacy_policy_accepted_version',
        widget.serverPrivacyVersion,
      );
      Log.i(
          '[PrivacyAgreementPage] Privacy policy version ${widget.serverPrivacyVersion} accepted');
    } catch (e) {
      Log.e('[PrivacyAgreementPage] Failed to save privacy acceptance',
          error: e);
    }

    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const MyApp()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    // 修改时间：2026-04-15  修改原因：根据当前语言传递 lang 参数给隐私政策页面，实现根据手机语言自动显示中文或英文
    final langCode = GetIt.I<UserConfigProvider>().getLanguageCode();
    final webLang = langCode.startsWith('zh') ? 'zh' : 'en';
    final privacyUrl =
        '${AppConfig.instance.urlServer}/Welcome/Privacy?lang=$webLang';

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('privacy.title')),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 隐私政策内容区域 (WebView 或回退方案)
            Expanded(
              child: PrivacyWebViewWidget(url: privacyUrl),
            ),
            const Divider(height: 1),
            // 底部同意区域
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                children: [
                  CheckboxListTile(
                    value: _agreed,
                    onChanged: (value) {
                      setState(() {
                        _agreed = value ?? false;
                      });
                    },
                    title: Text(
                      lang.translate('privacy.agree_checkbox'),
                      style: const TextStyle(fontSize: 14),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 8),
                  // 修改时间：2026-05-15  修改原因：添加隐私政策页面的退出按钮，支持多语言
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _agreed ? _onContinue : null,
                      style: ElevatedButton.styleFrom(
                        textStyle: const TextStyle(fontSize: 16),
                      ),
                      child: Text(lang.translate('privacy.continue')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: _onExit,
                      style: OutlinedButton.styleFrom(
                        textStyle: const TextStyle(fontSize: 16),
                      ),
                      child: Text(lang.translate('privacy.exit')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
