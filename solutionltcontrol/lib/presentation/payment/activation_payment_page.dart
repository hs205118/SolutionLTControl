import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/services/api/device_registry_api.dart';

class ActivationPaymentPage extends StatefulWidget {
  const ActivationPaymentPage({super.key});

  @override
  State<ActivationPaymentPage> createState() => _ActivationPaymentPageState();
}

class _ActivationPaymentPageState extends State<ActivationPaymentPage> {
  final DeviceRegistryApi _api = GetIt.I<DeviceRegistryApi>();
  final TextEditingController _codeCtrl = TextEditingController();
  String _status = '';

  Future<void> _activate() async {
    final lang = context.read<DownloadLanguageProvider>();
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      _setStatus(lang.translate('activation_payment.enter_code'));
      return;
    }
    try {
      final msg = await _api.activateCode(code);
      _setStatus(lang.translate('activation_payment.activate_success').replaceAll('{msg}', msg));
    } catch (e) {
      _setStatus(lang.translate('activation_payment.activate_failed').replaceAll('{error}', e.toString()));
    }
  }

  Future<void> _createOrder(String channel) async {
    final lang = context.read<DownloadLanguageProvider>();
    try {
      final orderNo = await _api.createOrder(
        channel: channel,
        amountCent: 9900,
        subject: 'Device dashboard plan',
      );
      _setStatus(lang.translate('activation_payment.order_created').replaceAll('{orderNo}', orderNo).replaceAll('{channel}', channel));
    } catch (e) {
      _setStatus(lang.translate('activation_payment.order_failed').replaceAll('{error}', e.toString()));
    }
  }

  void _setStatus(String value) {
    setState(() => _status = value);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    final displayStatus = _status.isEmpty ? lang.translate('activation_payment.not_operated') : _status;
    return Scaffold(
      appBar: AppBar(title: Text(lang.translate('activation_payment.title'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _codeCtrl,
              decoration: InputDecoration(
                labelText: lang.translate('activation_payment.activation_code'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(onPressed: _activate, child: Text(lang.translate('activation_payment.activate'))),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () => _createOrder('wechat'),
              child: Text(lang.translate('activation_payment.wechat_order')),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () => _createOrder('alipay'),
              child: Text(lang.translate('activation_payment.alipay_order')),
            ),
            const SizedBox(height: 22),
            Text(lang.translate('activation_payment.status_label').replaceAll('{status}', displayStatus)),
          ],
        ),
      ),
    );
  }
}
