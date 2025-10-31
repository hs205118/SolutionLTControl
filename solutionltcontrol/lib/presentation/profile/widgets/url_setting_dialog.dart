import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'dart:convert';

import '../../../config/language_provider.dart';

class UrlSettingDialog extends StatefulWidget {
  const UrlSettingDialog({Key? key}) : super(key: key);

  @override
  State<UrlSettingDialog> createState() => _UrlSettingDialogState();
}

class _UrlSettingDialogState extends State<UrlSettingDialog> {
  final TextEditingController _urlController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSavedUrl();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  // 加载已保存的URL
  Future<void> _loadSavedUrl() async {
    try {
      final savedUrl = AppConfig.instance.urlServer;
      if (savedUrl != "") {
        _urlController.text = savedUrl;
      }
    } catch (e) {
      // 忽略加载错误
    }
  }

  // 验证URL格式
  bool _isValidUrl(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.hasScheme && (uri.scheme == 'http' || uri.scheme == 'https');
    } catch (e) {
      return false;
    }
  }

  // 测试URL连接
  Future<bool> _testUrlConnection(String url) async {
    try {
      final fullUrl = url.endsWith('/')
          ? '${url}api/verifyServer/verify'
          : '$url/api/verifyServer/verify';

      final uri = Uri.parse(fullUrl);
      final response = await http
          .get(uri)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              throw Exception('连接超时');
            },
          );

      // 状态码必须在 200–399 之间
      if (response.statusCode >= 200 && response.statusCode < 400) {
        try {
          final data = json.decode(response.body);
          if (data is Map &&
              data['success'] == true &&
              data['message'] == 'VerifyPass') {
            return true;
          }
        } catch (_) {
          // JSON 解析失败也算失败
          return false;
        }
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // 保存URL到本地存储
  Future<void> _saveUrl(String url) async {
    AppConfig.instance.setUrlServer(url);
  }

  // 处理URL验证和保存
  Future<void> _handleUrlValidation() async {
    final lang = context.read<LanguageProvider>(); // 多语言
    final url = _urlController.text.trim()..replaceAll(RegExp(r'/+$'), '');

    // 清除之前的错误信息
    setState(() {
      _errorMessage = null;
    });

    // 检查URL是否为空
    if (url.isEmpty) {
      setState(() {
        _errorMessage = lang.translate('url_empty');
      });
      return;
    }

    // 检查URL格式
    if (!_isValidUrl(url)) {
      setState(() {
        _errorMessage = lang.translate('url_format_invalid');
      });
      return;
    }

    // 开始加载状态
    setState(() {
      _isLoading = true;
    });

    try {
      // 测试连接
      final isValid = await _testUrlConnection(url);

      if (isValid) {
        // 保存URL
        await _saveUrl(url);

        // 显示成功消息
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(lang.translate('url_set_success')),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
          Navigator.of(context).pop();
        }
      } else {
        setState(() {
          _errorMessage = lang.translate('url_connect_failed');
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage =
            '${lang.translate('url_test_failed_prefix')}: ${e.toString()}';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>(); // 多语言

    return AlertDialog(
      title: Text(lang.translate('set_server_address')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.translate('enter_server_url'),
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlController,
              enabled: !_isLoading,
              decoration: InputDecoration(
                hintText: 'https://example.com',
                border: const OutlineInputBorder(),
                errorText: _errorMessage,
                prefixIcon: const Icon(Icons.link),
              ),
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _handleUrlValidation(),
            ),
            if (_isLoading) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Text(lang.translate('validating_url')),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: Text(lang.translate('cancel')),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleUrlValidation,
          child: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(lang.translate('confirm')),
        ),
      ],
    );
  }

  // 显示对话框的方法
  void showUrlSettingDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false, // 防止在加载时误触关闭
      builder: (context) => const UrlSettingDialog(),
    );
  }
}
