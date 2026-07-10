import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:solutionltcontrol/config/app_config.dart';
import 'dart:convert';

import '../../../config/download_language_provider.dart';

class UrlSettingDialog extends StatefulWidget {
  final DownloadLanguageProvider languageProvider;
  final BuildContext parentContext; // 新增：保存外层 context

  const UrlSettingDialog(
      {super.key, required this.languageProvider, required this.parentContext});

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
      final response = await http.get(uri).timeout(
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
    // 修改时间：2026-07-10  修改原因：String.replaceAll 不会原地修改字符串，
    // 原写法会保留用户输入的尾部斜杠，从而拼出 //api/... 并导致验证失败。
    final url = _urlController.text.trim().replaceAll(RegExp(r'/+$'), '');

    // 清除之前的错误信息
    setState(() {
      _errorMessage = null;
    });

    // 检查URL是否为空
    if (url.isEmpty) {
      setState(() {
        _errorMessage = widget.languageProvider.translate('url_empty');
      });
      return;
    }

    // 检查URL格式
    if (!_isValidUrl(url)) {
      setState(() {
        _errorMessage = widget.languageProvider.translate('url_format_invalid');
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

      // 修改时间：2026-07-10  修改原因：HTTP 请求返回时对话框可能已被关闭，
      // 此时不能继续 setState/Navigator，避免异步竞态触发已 dispose 异常。
      if (!mounted) return;

      if (isValid) {
        await _saveUrl(url);

        if (!mounted) return;

        // 显示成功消息
        if (context.mounted) {
          // 先关闭对话框
          Navigator.of(context).pop();

          // 使用外层的 parentContext 显示 SnackBar
          if (widget.parentContext.mounted) {
            ScaffoldMessenger.of(widget.parentContext).clearSnackBars();
            ScaffoldMessenger.of(widget.parentContext).showSnackBar(
              SnackBar(
                content: Text(
                  widget.languageProvider.translate('url_set_success'),
                ),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 1),
              ),
            );
          }
        }
      } else {
        setState(() {
          _errorMessage = widget.languageProvider.translate(
            'url_connect_failed',
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            '${widget.languageProvider.translate('url_test_failed_prefix')}: ${e.toString()}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.languageProvider.translate('set_server_address')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.languageProvider.translate('enter_server_url'),
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlController,
              enabled: !_isLoading,
              scrollController: ScrollController(), // 添加滚动控制器
              decoration: InputDecoration(
                hintText: widget.languageProvider.translate('url_hint'),
                hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
                border: const OutlineInputBorder(),
                errorText: _errorMessage,
                errorMaxLines: 2, // 错误信息也可以多行
                prefixIcon: const Icon(Icons.link),
                suffixIcon: _urlController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          _urlController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              ),
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 14),
              onSubmitted: (_) => _handleUrlValidation(),
              onChanged: (value) => setState(() {}), // 为了刷新清除按钮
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
                  Text(widget.languageProvider.translate('validating_url')),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: Text(widget.languageProvider.translate('common.cancel')),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleUrlValidation,
          child: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.languageProvider.translate('common.confirm')),
        ),
      ],
    );
  }
}

// 显示对话框的方法
void showUrlSettingDialog(
  BuildContext context,
  DownloadLanguageProvider languageProvider,
) {
  showDialog(
    context: context,
    barrierDismissible: false, // 防止在加载时误触关闭
    builder: (dialogContext) => UrlSettingDialog(
        languageProvider: languageProvider, parentContext: context),
  );
}
