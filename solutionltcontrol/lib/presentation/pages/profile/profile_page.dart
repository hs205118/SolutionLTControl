import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/config_provider.dart';

import '../../../config/download_base_pack.dart';
import '../../../services/communication/multi_comm_manager.dart';
import '../common/login_page.dart';
import 'widgets/upgrade_language_page.dart';
import 'widgets/setting_config_page.dart';

import '../../../config/language_provider.dart';
import '../../../config/language_pack.dart';
import '../../../config/user_provider.dart';
import '../../../config/theme_provider.dart';
import '../../../config/app_theme.dart';

import '../../../config/app_config.dart';
import 'widgets/url_setting_dialog.dart';
import 'widgets/upgrade_config_page.dart';
import '../../../data/repositories/settings_config.dart';

class ProfilePage extends StatefulWidget {
  final MultiCommManager multi;

  const ProfilePage({Key? key, required this.multi}) : super(key: key);

  @override
  // ignore: library_private_types_in_public_api
  _ProfilePageState createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  int _tapCount = 0;
  DateTime? _lastTapTime;
  int _deviceQuantity = 1;

  @override
  void initState() {
    super.initState();
    _deviceQuantity = AppConfig.instance.deviceQuantity;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer4<
      UserProvider,
      LanguageProvider,
      ThemeProvider,
      ConfigProvider
    >(
      builder:
          (
            context,
            userProvider,
            languageProvider,
            themeProvider,
            configProvider,
            child,
          ) {
            return Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 用户信息卡片
                  _buildUserInfoCard(userProvider, languageProvider),
                  const SizedBox(height: 16),

                  // 设置选项
                  Expanded(
                    child: ListView(
                      children: [
                        // 设置
                        _buildSettingSection(
                          userProvider,
                          configProvider,
                          languageProvider,
                          themeProvider,
                        ),
                        const SizedBox(height: 16),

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
          padding: const EdgeInsets.all(16.0),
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
              const SizedBox(height: 16),
              Text(
                userProvider.isLoggedIn && userProvider.username != null
                    ? userProvider.username!
                    : userProvider.isLoggedIn
                    ? languageProvider.translate('logged_in_user')
                    : languageProvider.translate('not_logged_in'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              if (!userProvider.isLoggedIn)
                Text(
                  languageProvider.translate('click_to_login'),
                  style: TextStyle(
                    color: Theme.of(context).primaryColor,
                    fontSize: 14,
                  ),
                ),
              if (userProvider.isLoggedIn && userProvider.username != null)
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
    UserProvider userProvider,
    ConfigProvider configProvider,
    LanguageProvider languageProvider,
    ThemeProvider themeProvider,
  ) {
    return Card(
      child: Column(
        children: [
          //顶部设置按钮
          _buildSettingSectionSettings(languageProvider),
          const Divider(),
          // 当前语言显示
          _buildSettingSectionLanguage(configProvider, languageProvider),
          const Divider(),

          //更新配置
          _buildSettingSectionConfigUpdate(configProvider, languageProvider),
          const Divider(),

          // 当前主题显示，点击弹出选择
          _buildSettingSectionConfigSetting(languageProvider),
          const Divider(),

          //同步数据
          if (userProvider.isLoggedIn) ...[
            _buildSettingSectionDataSync(languageProvider),
            const Divider(),
            _buildSettingSectionDeviceQtySetting(
              configProvider,
              languageProvider,
            ),
            const Divider(),
          ],

          // 当前主题显示，点击弹出选择
          _buildSettingSectionCurrentTheme(themeProvider, languageProvider),
        ],
      ),
    );
  }

  Widget _buildSettingSectionSettings(LanguageProvider languageProvider) {
    return ListTile(
      leading: const Icon(Icons.language),
      title: Text(languageProvider.translate('settings')),
      onTap: _onTileTap,
    );
  }

  Widget _buildSettingSectionLanguage(
    ConfigProvider configProvider,
    LanguageProvider languageProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('current_language')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min, // 避免占满整行
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: DropdownButton<String>(
              value: languageProvider.currentLanguageCode,
              onChanged: (String? newValue) async {
                if (newValue != null) {
                  await languageProvider.changePackage(newValue);
                  //改多语言的时候，也修改配置文件
                  //如果该语言不存在，会返回失败，不执行修改
                  await configProvider.changePackage(newValue);
                }
              },
              items: languageProvider.supportedPackages.map((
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
      onTap: () => _showLanguagePacksPage(languageProvider),
    );
  }

  Widget _buildSettingSectionConfigUpdate(
    ConfigProvider configProvider,
    LanguageProvider languageProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('config_update')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min, // 避免占满整行
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: DropdownButton<String>(
              value: configProvider.currentLanguageCode,
              onChanged: (String? newValue) async {
                if (newValue != null) {
                  await configProvider.changePackage(newValue);
                }
              },
              items: configProvider.supportedPackages.map((ConfigPack pack) {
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
      onTap: () => _showConfigUpgradePage(configProvider, languageProvider),
    );
  }

  Widget _buildSettingSectionDataSync(LanguageProvider languageProvider) {
    return ListTile(
      title: Text(languageProvider.translate('data_sync')), // 数据同步
      trailing: FutureBuilder<bool>(
        future: AppConfig.instance.getSyncData(), // 异步获取默认值
        builder: (context, snapshot) {
          bool enabled = snapshot.data ?? false; // 默认关闭
          return StatefulBuilder(
            builder: (context, setState) {
              return Switch(
                value: enabled,
                onChanged: (bool value) async {
                  setState(() => enabled = value);
                  await AppConfig.instance.setSyncData(value); // 保存到配置
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildSettingSectionCurrentTheme(
    ThemeProvider themeProvider,
    LanguageProvider languageProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('current_theme')),
      trailing: Icon(Icons.arrow_forward_ios),
      onTap: () => _showThemeSelectionDialog(themeProvider, languageProvider),
    );
  }

  Widget _buildSettingSectionDeviceQtySetting(
    ConfigProvider configProvider,
    LanguageProvider languageProvider,
  ) {
    // 下拉选项
    final List<Map<String, dynamic>> deviceQtyOptions = [
      {'value': 1, 'label': '1'},
      {'value': 2, 'label': '2'},
      {'value': 3, 'label': '3'},
      {'value': 4, 'label': '4'},
      {'value': 5, 'label': '5'},
      {'value': 6, 'label': '6'},
      {'value': 7, 'label': '7'},
      {'value': 8, 'label': '8'},
      {'value': 9, 'label': '9'},
      {'value': 10, 'label': '10'},
      {
        'value': -1,
        'label': languageProvider.translate('device_quantity_not_limited'),
      },
    ];

    return ListTile(
      title: Text(languageProvider.translate('device_quantity_settings')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: DropdownButton<int>(
              value: _deviceQuantity, // 当前选中项
              onChanged: (int? newQty) async {
                // 写入配置文件（持久化）并通知刷新
                if (newQty == null) return;
                setState(() {
                  _deviceQuantity = newQty;
                });
                await AppConfig.instance.setDeviceQuantity(newQty);
              },
              items: deviceQtyOptions.map((Map<String, dynamic> label) {
                return DropdownMenuItem<int>(
                  value: label['value'],
                  child: Text(label['label']),
                );
              }).toList(),
            ),
          ),
          const SizedBox(width: 20),
          const Icon(Icons.arrow_forward_ios, size: 16),
        ],
      ),
      // 可选：如果你也想点击整行进入详页，这里可以跳转到“设备数量说明/帮助页”
      // onTap: () => _showDeviceQtyHelpPage(),
    );
  }

  Widget _buildSettingSectionConfigSetting(LanguageProvider languageProvider) {
    return ListTile(
      title: Text(languageProvider.translate('config_settings')),
      trailing: Icon(Icons.arrow_forward_ios),
      onTap: () => _showSettingConfigPage(),
    );
  }

  void _onTileTap() {
    final now = DateTime.now();
    if (_lastTapTime == null ||
        now.difference(_lastTapTime!) > const Duration(seconds: 1)) {
      // 超过2秒，重置计数
      _tapCount = 0;
    }
    _lastTapTime = now;
    _tapCount++;

    if (_tapCount >= 10) {
      _tapCount = 0;
      showUrlSettingDialog(context);
    }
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
                  onTap: () async {
                    // 保存主题设置到仓库
                    await AppConfig.instance.setThemeIndex(index);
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

  // 显示语言包下载页面
  void _showLanguagePacksPage(LanguageProvider languageProvider) async {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            UpgradeLanguagePage(languageProvider: languageProvider),
      ),
    );
  }

  void _showConfigUpgradePage(
    ConfigProvider configProvider,
    LanguageProvider languageProvider,
  ) async {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => UpgradeConfigPage(
          configProvider: configProvider,
          languageProvider: languageProvider,
        ),
      ),
    );
  }

  void _showSettingConfigPage() async {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => SettingConfigPage(multi: widget.multi),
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
          // 只有在已登录时才显示退出登录选项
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
            // 登录成功后的回调，刷新当前页面状态
            Navigator.of(context).pop();
            if (mounted) {
              setState(() {
                // 触发页面重建以反映登录状态变化
              });
            }
          },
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
          '• 数据采集\n'
          '• 巡检\n'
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
              // 退出登录后刷新页面状态
              if (mounted) {
                setState(() {
                  // 触发页面重建以反映登录状态变化
                });
              }
            },
            child: Text(languageProvider.translate('confirm')),
          ),
        ],
      ),
    );
  }
}
