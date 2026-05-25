import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/services/api/device_registry_api.dart';

class ActivationPaymentPage extends StatefulWidget {
  const ActivationPaymentPage({super.key});

  @override
  State<ActivationPaymentPage> createState() => _ActivationPaymentPageState();
}

class _ActivationPaymentPageState extends State<ActivationPaymentPage> {
  final DeviceRegistryApi _api = GetIt.I<DeviceRegistryApi>();
  final TextEditingController _codeCtrl = TextEditingController();
  String _status = '未操作';

  Future<void> _activate() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      _setStatus('请输入激活码');
      return;
    }
    try {
      final msg = await _api.activateCode(code);
      _setStatus('激活成功: $msg');
    } catch (e) {
      _setStatus('激活失败: $e');
    }
  }

  Future<void> _createOrder(String channel) async {
    try {
      final orderNo = await _api.createOrder(
        channel: channel,
        amountCent: 9900,
        subject: 'Device dashboard plan',
      );
      _setStatus('订单创建成功: $orderNo（$channel）');
    } catch (e) {
      _setStatus('下单失败: $e');
    }
  }

  void _setStatus(String value) {
    setState(() => _status = value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('激活与支付')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _codeCtrl,
              decoration: const InputDecoration(
                labelText: '激活码',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(onPressed: _activate, child: const Text('激活')),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () => _createOrder('wechat'),
              child: const Text('微信下单'),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () => _createOrder('alipay'),
              child: const Text('支付宝下单'),
            ),
            const SizedBox(height: 22),
            Text('状态: $_status'),
          ],
        ),
      ),
    );
  }
}
