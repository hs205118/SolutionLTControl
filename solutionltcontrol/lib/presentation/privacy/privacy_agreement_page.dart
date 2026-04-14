import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app.dart';
import '../../config/app_config.dart';
import '../../config/download_language_provider.dart';
import '../../core/utils/log.dart';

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

  Future<void> _openPrivacyPolicy() async {
    final url = '${AppConfig.instance.urlServer}/Welcome/Privacy';
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context
                    .read<DownloadLanguageProvider>()
                    .translate('privacy.load_failed'),
              ),
            ),
          );
        }
      }
    } catch (e) {
      Log.e('[PrivacyAgreementPage] Failed to open privacy policy URL',
          error: e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context
                  .read<DownloadLanguageProvider>()
                  .translate('privacy.load_failed'),
            ),
          ),
        );
      }
    }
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

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('privacy.title')),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Icon and hint text
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const SizedBox(height: 32),
                      Icon(
                        Icons.privacy_tip_outlined,
                        size: 72,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        lang.translate('privacy.read_policy_hint'),
                        style: Theme.of(context).textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 32),
                      // "Read Privacy Policy" button
                      OutlinedButton.icon(
                        onPressed: _openPrivacyPolicy,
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
                ),
              ),
              const Divider(),
              const SizedBox(height: 8),
              // Checkbox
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
              const SizedBox(height: 12),
              // Continue button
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
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
