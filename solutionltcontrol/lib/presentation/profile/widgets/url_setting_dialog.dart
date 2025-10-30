import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'dart:convert';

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
      if (savedUrl != null) {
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
    final url = _urlController.text.trim()..replaceAll(RegExp(r'/+$'), '');

    // 清除之前的错误信息
    setState(() {
      _errorMessage = null;
    });

    // 检查URL是否为空
    if (url.isEmpty) {
      setState(() {
        _errorMessage = 'URL不能为空';
      });
      return;
    }

    // 检查URL格式
    if (!_isValidUrl(url)) {
      setState(() {
        _errorMessage = 'URL格式不正确，请输入有效的HTTP或HTTPS地址';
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
            const SnackBar(
              content: Text('URL设置成功！'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
          Navigator.of(context).pop();
        }
      } else {
        setState(() {
          _errorMessage = '无法连接到该URL，请检查地址是否正确或网络是否正常';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = '连接测试失败：${e.toString()}';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('设置服务器地址'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('请输入服务器URL地址：', style: TextStyle(fontSize: 14)),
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
              const Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text('正在验证URL...'),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleUrlValidation,
          child: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('确定'),
        ),
      ],
    );
  }
}

// 显示对话框的方法
void showUrlSettingDialog(BuildContext context) {
  showDialog(
    context: context,
    barrierDismissible: false, // 防止在加载时误触关闭
    builder: (context) => const UrlSettingDialog(),
  );
}
