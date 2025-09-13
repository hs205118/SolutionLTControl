import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'login_page.dart';
import '../../../config/language_provider.dart';
import '../../../config/user_provider.dart';
import '../../../config/theme_provider.dart';
import '../../../config/app_theme.dart';
import '../../../config/app_theme.dart';

class ProfilePage extends StatefulWidget {
  @override
  _ProfilePageState createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  @override
  Widget build(BuildContext context) {
    return Consumer3<UserProvider, LanguageProvider, ThemeProvider>(
      builder: (context, userProvider, languageProvider, themeProvider, child) {
        return Padding(
          padding: EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 用户信息卡片
              _buildUserInfoCard(userProvider, languageProvider),
              SizedBox(height: 16),

              // 设置选项
              Expanded(
                child: ListView(
                  children: [
                    // 设置
                    _buildSettingSection(languageProvider, themeProvider),
                    SizedBox(height: 16),

                    // 关于和退出
                    _buildOtherSection(userProvider, languageProvider),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUserInfoCard(
    UserProvider userProvider,
    LanguageProvider languageProvider,
  ) {
    return Card(
      child: InkWell(
        onTap: !userProvider.isLoggedIn ? () => _navigateToLogin() : null,
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Column(
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: userProvider.isLoggedIn
                    ? Theme.of(context).primaryColor
                    : Colors.grey,
                child: Icon(
                  userProvider.isLoggedIn ? Icons.person : Icons.person_outline,
                  size: 40,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 16),
              Text(
                userProvider.isLoggedIn
                    ? userProvider.username ??
                          languageProvider.translate('logged_in_as')
                    : languageProvider.translate('not_logged_in'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              SizedBox(height: 8),
              if (!userProvider.isLoggedIn)
                Text(
                  languageProvider.translate('click_to_login'),
                  style: TextStyle(
                    color: Theme.of(context).primaryColor,
                    fontSize: 14,
                  ),
                ),
              if (userProvider.isLoggedIn)
                Text(
                  '${languageProvider.translate('logged_in_as')}: ${userProvider.username}',
                  style: TextStyle(color: Colors.grey[600], fontSize: 14),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingSection(
    LanguageProvider languageProvider,
    ThemeProvider themeProvider,
  ) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.language),
            title: Text(languageProvider.translate('settings')),
            //subtitle: Text(languageProvider.translate('current_language')),
          ),
          Divider(),
          // 当前语言显示
          ListTile(
            title: Text(languageProvider.translate('current_language')),
            trailing: Row(
              mainAxisSize: MainAxisSize.min, // 避免占满整行
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: DropdownButton<String>(
                    value: languageProvider.currentLanguage,
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        languageProvider.changeLanguage(newValue);
                      }
                    },
                    items: languageProvider.downloadedLanguages.map((
                      LanguagePack pack,
                    ) {
                      return DropdownMenuItem<String>(
                        value: pack.code,
                        child: Text(pack.name),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(width: 20), // 保持一点间距
                const Icon(Icons.arrow_forward_ios, size: 16),
              ],
            ),
            onTap: () =>
                _showThemeSelectionDialog(themeProvider, languageProvider),
          ),
          Divider(),
          // 当前主题显示，点击弹出选择
          ListTile(
            title: Text(languageProvider.translate('current_theme')),
            trailing: Icon(Icons.arrow_forward_ios),
            onTap: () =>
                _showThemeSelectionDialog(themeProvider, languageProvider),
          ),
        ],
      ),
    );
  }

  // 显示主题选择对话框
  void _showThemeSelectionDialog(
    ThemeProvider themeProvider,
    LanguageProvider languageProvider,
  ) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(languageProvider.translate('theme_settings')),
          content: Container(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: AppThemes.themes.length,
              itemBuilder: (context, index) {
                final theme = AppThemes.themes[index];
                final scheme = theme.colorScheme;
                return ListTile(
                  leading: CircleAvatar(backgroundColor: scheme.primary),
                  title: Text(
                    languageProvider.translate('theme_${index + 1}') ??
                        "${languageProvider.translate('theme')} ${index + 1}",
                  ),
                  trailing: themeProvider.themeIndex == index
                      ? const Icon(Icons.check, color: Colors.green)
                      : null,
                  onTap: () {
                    themeProvider.setTheme(index);
                    Navigator.of(context).pop();
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(languageProvider.translate('cancel')),
            ),
          ],
        );
      },
    );
  }

  Widget _buildThemeSection(
    ThemeProvider themeProvider,
    LanguageProvider languageProvider,
  ) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.palette),
            title: Text(languageProvider.translate('theme_settings')),
            subtitle: Text(languageProvider.translate('current_theme')),
          ),
          Divider(),
          // 主题选择
          ...List.generate(AppThemes.themes.length, (index) {
            final theme = AppThemes.themes[index];
            final scheme = theme.colorScheme;
            return ListTile(
              leading: CircleAvatar(backgroundColor: scheme.primary),
              title: Text(
                languageProvider.translate('theme_${index + 1}') ??
                    "${languageProvider.translate('theme')} ${index + 1}",
              ),
              trailing: Radio<int>(
                value: index,
                groupValue: themeProvider.themeIndex,
                onChanged: (int? value) {
                  if (value != null) {
                    themeProvider.setTheme(value);
                  }
                },
              ),
              onTap: () {
                themeProvider.setTheme(index);
              },
            );
          }),
        ],
      ),
    );
  }

  Widget _buildOtherSection(
    UserProvider userProvider,
    LanguageProvider languageProvider,
  ) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.info),
            title: Text(languageProvider.translate('about')),
            trailing: Icon(Icons.arrow_forward_ios),
            onTap: () => _showAboutDialog(languageProvider),
          ),
          if (userProvider.isLoggedIn) ...[
            Divider(),
            ListTile(
              leading: Icon(Icons.logout, color: Colors.red),
              title: Text(
                languageProvider.translate('logout'),
                style: TextStyle(color: Colors.red),
              ),
              trailing: Icon(Icons.arrow_forward_ios),
              onTap: () => _showLogoutDialog(userProvider, languageProvider),
            ),
          ],
        ],
      ),
    );
  }

  void _navigateToLogin() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => LoginPage(
          onLoginSuccess: () {
            // 登录成功后的回调
            Navigator.of(context).pop();
          },
        ),
      ),
    );
  }

  void _showLanguagePackDialog(LanguageProvider languageProvider) async {
    // 获取可用语言包
    await languageProvider.fetchAvailableLanguages();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(languageProvider.translate('download_language_pack')),
          content: Container(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: languageProvider.availableLanguages.length,
              itemBuilder: (context, index) {
                final pack = languageProvider.availableLanguages[index];
                final isDownloaded = languageProvider.downloadedLanguages.any(
                  (downloaded) => downloaded.code == pack.code,
                );

                return ListTile(
                  title: Text(pack.name),
                  subtitle: Text('${pack.code} ${pack.version ?? ''}'),
                  trailing: isDownloaded
                      ? Icon(Icons.check_circle, color: Colors.green)
                      : TextButton(
                          onPressed: () async {
                            Navigator.of(context).pop();
                            _downloadLanguagePack(pack, languageProvider);
                          },
                          child: Text(
                            languageProvider.translate('downloading'),
                          ),
                        ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(languageProvider.translate('cancel')),
            ),
          ],
        );
      },
    );
  }

  void _downloadLanguagePack(
    LanguagePack pack,
    LanguageProvider languageProvider,
  ) async {
    // 显示下载进度
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(languageProvider.translate('downloading')),
            ],
          ),
        );
      },
    );

    bool success = await languageProvider.downloadLanguagePack(pack);

    Navigator.of(context).pop(); // 关闭进度对话框

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? languageProvider.translate('download_success')
              : languageProvider.translate('download_failed'),
        ),
      ),
    );
  }

  void _showAboutDialog(LanguageProvider languageProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(languageProvider.translate('about')),
        content: Text(
          '${languageProvider.translate('app_name')} v1.0\n\n'
          '功能包括：\n'
          '• 用户登录注册\n'
          '• 数据查询\n'
          '• 文件同步\n'
          '• 多语言支持\n'
          '• 主题切换',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(languageProvider.translate('confirm')),
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog(
    UserProvider userProvider,
    LanguageProvider languageProvider,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(languageProvider.translate('confirm_logout')),
        content: Text(languageProvider.translate('logout_message')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(languageProvider.translate('cancel')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              userProvider.logout();
            },
            child: Text(languageProvider.translate('confirm')),
          ),
        ],
      ),
    );
  }
}
