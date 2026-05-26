// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/presentation/common/user_utils.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';
import 'package:get_it/get_it.dart';
import '../../../config/app_config.dart';
import '../../config/download_language_provider.dart';
import 'register_page.dart';
import 'forgot_password_page.dart';
import '../../services/device/device_registry_cache_service.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback onLoginSuccess;

  const LoginPage({super.key, required this.onLoginSuccess});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  Future<void> _login() async {
    final lang = context.read<DownloadLanguageProvider>();
    final simpleDataProcessor = context.read<SimpleDataProcessor>();
    final databaseDataStorage = simpleDataProcessor.storage;

    setState(() {
      _isLoading = true;
    });
    String strUserCode = _usernameController.text;
    try {
      final response = await http.post(
        Uri.parse('${AppConfig.instance.urlServer}/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'UserCode': strUserCode,
          'UserPwd': _passwordController.text,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['Success']) {
          final userProvider = Provider.of<UserProvider>(
            context,
            listen: false,
          );
          // 2026-04-16: Use server-returned UserCode (login_name) instead of user input,
          // so email login still uses account name for data sync
          final String loginUserCode =
              (data['UserCode'] as String?)?.isNotEmpty == true
                  ? data['UserCode']
                  : strUserCode;
          // 设置用户信息
          await userProvider.login(
              loginUserCode, data['UserName'], data['Token']);

          // 切换到“当前用户”的配置作用域
          await applyUserScope();

          //把匿名的数据全部同步到当前用户
          await databaseDataStorage.transferAnonymousDataToUser(loginUserCode);

/*
//20260526: 999999999999999
//暂时先屏蔽这个功能发布版本后再启用
          // 拉取设备台账并缓存，支持重装/重新登录后的设备恢复入口
          try {
            await GetIt.I<DeviceRegistryCacheService>().refreshFromServer();
          } catch (e) {
            Log.w('登录后拉取设备台账失败: $e');
          }
          */

          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(data['Message'])));

          widget.onLoginSuccess();
        } else {
          Log.i('登录失败 (API): ${response.body}');
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(data['Message'])));
        }
      } else {
        Log.i('登录请求错误 (${response.statusCode}): ${response.body}');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.translate('login.error.invalid_credentials')),
          ),
        );
      }
    } catch (e) {
      Log.i('登录异常: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${lang.translate('login.error.network')}: $e')),
      );
    }

    setState(() {
      _isLoading = false;
    });
  }

  void _navigateToRegister() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const RegisterPage()));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(lang.translate('login.title'))),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Center(
          child: SingleChildScrollView(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_circle,
                      size: 80,
                      color: Theme.of(context).primaryColor,
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _usernameController,
                      decoration: InputDecoration(
                        labelText: lang.translate('login.username'),
                        hintText: lang.translate('login.username_hint'),
                        prefixIcon: const Icon(Icons.person),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _passwordController,
                      decoration: InputDecoration(
                        labelText: lang.translate('login.password'),
                        prefixIcon: const Icon(Icons.lock),
                        border: const OutlineInputBorder(),
                      ),
                      obscureText: true,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _login,
                        child: _isLoading
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : Text(
                                lang.translate('login.submit'),
                                style: const TextStyle(fontSize: 16),
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton(
                          onPressed: _navigateToRegister,
                          child:
                              Text(lang.translate('login.no_account_register')),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) =>
                                    const ForgotPasswordPage(),
                              ),
                            );
                          },
                          child: Text(lang.translate('login.forgot_password')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
