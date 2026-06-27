import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/app_config.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/presentation/common/login_page.dart';
import 'package:solutionltcontrol/presentation/common/user_utils.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';

/// 账号与安全页面
/// 提供删除账号（注销账号）功能，满足 Apple App Store 审核要求。
class AccountSecurityPage extends StatefulWidget {
  const AccountSecurityPage({super.key});

  @override
  State<AccountSecurityPage> createState() => _AccountSecurityPageState();
}

class _AccountSecurityPageState extends State<AccountSecurityPage> {
  bool _isDeleting = false;

  Future<bool> _confirmDeleteAccount(DownloadLanguageProvider lang) async {
    final code = (Random().nextInt(900) + 100).toString();
    final controller = TextEditingController();
    var inputMatches = false;

    final result = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title:
                  Text(lang.translate('account_security.delete_confirm_title')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lang
                      .translate('account_security.delete_confirm_content')),
                  const SizedBox(height: 16),
                  Text(
                    lang.translate(
                        'account_security.delete_confirm_code_prompt'),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    code,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0,
                        ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    maxLength: 3,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: lang.translate(
                        'account_security.delete_confirm_code_label',
                      ),
                      hintText: lang.translate(
                        'account_security.delete_confirm_code_hint',
                      ),
                      counterText: '',
                    ),
                    onChanged: (value) {
                      setDialogState(() {
                        inputMatches = value == code;
                      });
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(lang.translate('common.cancel')),
                ),
                ElevatedButton(
                  onPressed: inputMatches
                      ? () => Navigator.of(dialogContext).pop(true)
                      : null,
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  child: Text(
                    lang.translate('account_security.delete_confirm_btn'),
                  ),
                ),
              ],
            ),
          ),
        ) ??
        false;

    controller.dispose();
    return result;
  }

  /// 发起删除账号流程：
  /// 1. 弹出确认对话框
  /// 2. 调用服务端删除API
  /// 3. 清理本地数据库和 SharedPreferences
  /// 4. 退出登录并跳转到登录页
  Future<void> _deleteAccount() async {
    final lang = context.read<DownloadLanguageProvider>();
    final userProvider = context.read<UserProvider>();

    final bool confirmed = await _confirmDeleteAccount(lang);

    if (!confirmed || _isDeleting) {
      return;
    }

    final token = userProvider.token;
    if (token == null || token.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.translate('account_security.not_logged_in')),
        ),
      );
      return;
    }

    setState(() {
      _isDeleting = true;
    });

    // 修改时间：2026-06-04  修改原因：实现账号删除完整链路，调用后端删除接口并清理本地数据后返回登录页
    final deletingUserCode = userProvider.userCode;
    final deletingUserName = userProvider.username;

    try {
      final response = await http
          .post(
            Uri.parse('${AppConfig.instance.urlServer}/api/user/deleteAccount'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({}),
          )
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final text = utf8.decode(response.bodyBytes, allowMalformed: true);
        if (!text.trimLeft().startsWith('{')) {
          Log.e('[AccountSecurity] deleteAccount returned non-JSON response');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(lang.translate('account_security.delete_failed')),
            ),
          );
          return;
        }
        final data = (jsonDecode(text) as Map).cast<String, dynamic>();
        final success = data['Success'] == true;
        if (!success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['Message']?.toString() ??
                    lang.translate('account_security.delete_failed'),
              ),
            ),
          );
          return;
        }

        // 清理本地数据
        if (deletingUserCode != null && deletingUserCode.isNotEmpty) {
          await GetIt.I<AppDatabase>().purgeUserData(deletingUserCode);
        }
        await userProvider.clearLocalAccountArtifacts(
          username: deletingUserName,
        );
        await userProvider.logout();
        await applyUserScope();

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.translate('account_security.delete_success')),
          ),
        );

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (context) => LoginPage(
              onLoginSuccess: () {
                Navigator.of(context).pop();
              },
            ),
          ),
          (route) => route.isFirst,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lang.translate('account_security.delete_failed_http')} ${response.statusCode}',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('${lang.translate('account_security.delete_failed')}: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('account_security')),
      ),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: Text(
              lang.translate('delete_account'),
              style: const TextStyle(color: Colors.red),
            ),
            subtitle: Text(lang.translate('account_security.delete_desc')),
            trailing: _isDeleting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.arrow_forward_ios),
            onTap: _isDeleting ? null : _deleteAccount,
          ),
        ],
      ),
    );
  }
}
