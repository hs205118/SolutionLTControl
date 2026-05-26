import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/presentation/common/user_utils.dart';
import 'package:solutionltcontrol/presentation/sync/data_sync_page.dart';
import 'widgets/setting_section_current_theme_dialog.dart';
import 'widgets/upgrade_language_page.dart';
import 'widgets/setting_config_page.dart';
import 'widgets/url_setting_dialog.dart';
import 'widgets/upgrade_config_page.dart';
import 'widgets/enable_mock_device_dialog.dart';
import '../common/login_page.dart';
import '../../config/download_language_provider.dart';
import '../../config/user_provider.dart';
import '../../config/theme_provider.dart';
import '../../config/download_base_pack.dart';
import '../../config/download_config_provider.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import '../device/device_registry_page.dart';
import '../payment/activation_payment_page.dart';
import '../dashboard/dashboard_webview_page.dart';

/// “我的”页面 - 应用程序的主要设置和用户信息中心。
/// 这是一个 StatefulWidget，因为它需要管理一些内部状态，例如连续点击次数。
class ProfilePage extends StatefulWidget {
  /// 通信管理器实例，从父级 Widget (HomePage) 传递而来。
  /// 用于后续可能需要与硬件设备交互的功能，例如在设置页面中。
  final MultiCommManager multi;

  /// 构造函数，接收一个必需的 `multi` 参数。
  const ProfilePage({super.key, required this.multi});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

/// `ProfilePage` 的状态管理类。
class _ProfilePageState extends State<ProfilePage> {
  // 用于实现"连续点击10次进入隐藏设置"功能的计数器。
  int _tapCount = 0;
  // 记录上一次点击的时间，用于判断是否重置计数器。
  DateTime? _lastTapTime;
  // 用于存储和显示当前设置的设备数量。
  int _deviceQuantity = 1;

  // 用于实现"3秒内点击10次启用模拟设备对话框"功能的计数器。
  int _mockDeviceTapCount = 0;
  // 记录上一次点击的时间，用于判断是否重置计数器。
  DateTime? _mockDeviceLastTapTime;

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    // 使用 Consumer4 来同时监听四个不同的 Provider。
    // 当 UserProvider, LanguageProvider, ThemeProvider 或 ConfigProvider 中的任何一个
    // 调用了 notifyListeners() 时，这个 builder 函数就会被重新执行，从而更新UI。
    return Consumer6<UserProvider, DownloadLanguageProvider, ThemeProvider,
        DownloadConfigProvider, UserConfigProvider, RunningSectionProvider>(
      builder: (
        context,
        userProvider,
        languageProvider,
        themeProvider,
        configProvider,
        configUserProvider,
        runningSectionProvider,
        child,
      ) {
        //读取当前支持的设备数量
        _deviceQuantity = configUserProvider.getDeviceQuantity();

        // 使用 Padding 作为根布局，为整个页面提供边距。
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 顶部区域：显示用户信息或登录提示。
              _buildUserInfoCard(userProvider, languageProvider),
              const SizedBox(height: 16),

              // 中间区域：包含所有设置选项的滚动列表。
              Expanded(
                child: ListView(
                  children: [
                    // “设置”部分，包含语言、配置、主题等。
                    _buildSettingSection(
                        userProvider,
                        configProvider,
                        languageProvider,
                        themeProvider,
                        configUserProvider,
                        runningSectionProvider),
                    const SizedBox(height: 16),

                    // “其他”部分，包含关于和退出登录。
                    _buildOtherSection(userProvider, languageProvider,
                        configUserProvider, runningSectionProvider),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建用户信息卡片UI。
  Widget _buildUserInfoCard(
    UserProvider userProvider,
    DownloadLanguageProvider languageProvider,
  ) {
    return Card(
      child: InkWell(
        // 如果用户未登录，则允许点击卡片以导航到登录页面。
        onTap: !userProvider.isLoggedIn ? () => _navigateToLogin() : null,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              CircleAvatar(
                radius: 40,
                // 根据登录状态显示不同的背景色。
                backgroundColor: userProvider.isLoggedIn
                    ? Theme.of(context).primaryColor
                    : Colors.grey,
                child: Icon(
                  // 根据登录状态显示不同的图标。
                  userProvider.isLoggedIn ? Icons.person : Icons.person_outline,
                  size: 40,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                // 根据登录状态和用户名是否存在，显示不同的文本。
                userProvider.isLoggedIn && userProvider.username != null
                    ? userProvider.username!
                    : userProvider.isLoggedIn
                        ? languageProvider.translate('logged_in_user')
                        : languageProvider.translate('not_logged_in'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              // 如果未登录，显示“点击登录”提示。
              if (!userProvider.isLoggedIn)
                Text(
                  languageProvider.translate('click_to_login'),
                  style: TextStyle(
                    color: Theme.of(context).primaryColor,
                    fontSize: 14,
                  ),
                ),
              // 如果已登录，显示用户名。
              if (userProvider.isLoggedIn && userProvider.username != null)
                Text(
                  '${languageProvider.translate('logged_in_as')}: ${userProvider.userCode}',
                  style: TextStyle(color: Colors.grey[600], fontSize: 14),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建包含多个设置项的卡片UI。
  Widget _buildSettingSection(
    UserProvider userProvider,
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider languageProvider,
    ThemeProvider themeProvider,
    UserConfigProvider userConfigProvider,
    RunningSectionProvider runningSectionProvider,
  ) {
    return Card(
      child: Column(
        children: [
          // “设置”标题，也是触发隐藏功能的入口。
          _buildSettingSectionSettings(languageProvider),
          const Divider(),
          // 语言切换设置。
          _buildSettingSectionLanguage(
            configProvider,
            languageProvider,
            userConfigProvider,
          ),
          const Divider(),
          if (!userConfigProvider.getUseLiteMode()) ...[
            // 配置文件更新设置。
            _buildSettingSectionConfigUpdate(
              configProvider,
              languageProvider,
              userConfigProvider,
            ),
            const Divider(),
            // 配置设置入口。
            _buildSettingSectionConfigSetting(languageProvider),
            const Divider(),
          ],

          // 使用精简模式设置。
          _buildSettingSectionUseSimpleMode(
              languageProvider, userConfigProvider, runningSectionProvider),
          const Divider(),
          // 仅在用户登录后才显示的设置项。
          if (userProvider.isLoggedIn) ...[
            if (!userConfigProvider.getUseLiteMode()) ...[
              // 启用巡检的功能
              _buildSettingSectionUseInspection(
                  languageProvider, userConfigProvider, runningSectionProvider),
              const Divider(),
            ],

            // 数据同步开关。
            _buildSettingSectionDataSync(languageProvider, userConfigProvider),
            const Divider(),
            // 设备数量设置。
            _buildSettingSectionDeviceQtySetting(
              configProvider,
              languageProvider,
              userConfigProvider,
            ),
            const Divider(),
          ],
          // 主题切换设置。
          _buildSettingSectionCurrentTheme(
            context,
            themeProvider,
            languageProvider,
            userConfigProvider,
          ),
        ],
      ),
    );
  }

  /// 构建“设置”标题栏，并绑定连续点击事件。
  Widget _buildSettingSectionSettings(
    DownloadLanguageProvider languageProvider,
  ) {
    return ListTile(
      leading: const Icon(Icons.language),
      title: Text(languageProvider.translate('settings')),
      onTap: () {
        _onTileTap(languageProvider);
      }, // 绑定点击事件处理函数。
    );
  }

  /// 构建语言切换下拉菜单和入口。
  Widget _buildSettingSectionLanguage(
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider languageProvider,
    UserConfigProvider userConfigProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('current_language')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min, // 使 Row 的宽度适应其子组件。
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: DropdownButton<String>(
              value: languageProvider.getLanguageCode(
                userConfigProvider,
              ), // 当前选中的语言代码。
              onChanged: (String? newValue) async {
                if (newValue != null) {
                  // 调用 LanguageProvider 切换语言包。
                  await languageProvider.changePackage(
                    newValue,
                    userConfigProvider,
                    false,
                  );
                  // 同时尝试切换 ConfigProvider 中的语言，以保持一致。
                  await configProvider.changePackage(
                    newValue,
                    userConfigProvider,
                    false,
                  );
                }
              },
              // 从 LanguageProvider 获取支持的语言包列表并构建菜单项。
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
          const SizedBox(width: 20),
          const Icon(Icons.arrow_forward_ios, size: 16),
        ],
      ),
      // 点击整行可以进入语言包下载/管理页面。
      onTap: () => _showLanguagePacksPage(languageProvider),
    );
  }

  /// 构建配置文件更新下拉菜单和入口。
  Widget _buildSettingSectionConfigUpdate(
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider languageProvider,
    UserConfigProvider userConfigProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('config_update')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: DropdownButton<String>(
              value: configProvider.getLanguageCode(userConfigProvider),
              onChanged: (String? newValue) async {
                if (newValue != null) {
                  await configProvider.changePackage(
                    newValue,
                    userConfigProvider,
                    false,
                  );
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
          const SizedBox(width: 20),
          const Icon(Icons.arrow_forward_ios, size: 16),
        ],
      ),
      onTap: () => _showConfigUpgradePage(configProvider, languageProvider),
    );
  }

  //使用精简模式
  Widget _buildSettingSectionUseSimpleMode(
      DownloadLanguageProvider languageProvider,
      UserConfigProvider configUserProvider,
      RunningSectionProvider runningSectionProvider) {
    return GestureDetector(
      onTap: () {
        _onMockDeviceTileTap(languageProvider, configUserProvider);
      },
      child: ListTile(
        title: Text(languageProvider.translate('use_lite_mode')),
        trailing: FutureBuilder<bool>(
          // 使用 FutureBuilder 来异步获取 `enable_inspection` 的初始值。
          future: configUserProvider.getUseLiteModeSync(),
          builder: (context, snapshot) {
            // 如果 future 完成，则使用其结果；否则使用默认值 false。
            bool enabled = snapshot.data ?? false;
            // 使用 StatefulBuilder 来管理 Switch 的局部状态，避免整个页面重绘。
            return StatefulBuilder(
              builder: (context, setState) {
                return Switch(
                  value: enabled,
                  onChanged: (bool value) async {
                    // 仅当试图关闭且当前处于巡检中时拦截
                    if (!value &&
                        runningSectionProvider.hasConnectedDevices == true) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(languageProvider
                                .translate("update_before_disconect_devices"))),
                      );
                      return; // 不更新状态、不持久化
                    }
                    // 更新局部UI状态。
                    setState(() => enabled = value);
                    // 将新值持久化到 AppConfig 中。
                    await configUserProvider.setUseLiteMode(value);
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  //启用或者不启用巡检
  Widget _buildSettingSectionUseInspection(
      DownloadLanguageProvider languageProvider,
      UserConfigProvider configUserProvider,
      RunningSectionProvider runningSectionProvider) {
    return ListTile(
      title: Text(languageProvider.translate('enable_inspection')),
      trailing: FutureBuilder<bool>(
        // 使用 FutureBuilder 来异步获取 `enable_inspection` 的初始值。
        future: configUserProvider.getEnableInspection(),
        builder: (context, snapshot) {
          // 如果 future 完成，则使用其结果；否则使用默认值 false。
          bool enabled = snapshot.data ?? true;
          // 使用 StatefulBuilder 来管理 Switch 的局部状态，避免整个页面重绘。
          return StatefulBuilder(
            builder: (context, setState) {
              return Switch(
                value: enabled,
                onChanged: (bool value) async {
                  // 仅当试图关闭且当前处于巡检中时拦截
                  if (!value &&
                      runningSectionProvider.getIsInspection() == true) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(languageProvider
                              .translate("limit_inspection_shutdown"))),
                    );
                    return; // 不更新状态、不持久化
                  }
                  // 更新局部UI状态。
                  setState(() => enabled = value);
                  // 将新值持久化到 AppConfig 中。
                  await configUserProvider.setEnableInspection(value);
                },
              );
            },
          );
        },
      ),
    );
  }

  /// 构建数据同步开关UI。
  Widget _buildSettingSectionDataSync(
    DownloadLanguageProvider languageProvider,
    UserConfigProvider userConfigProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('data_sync')),
      trailing: FutureBuilder<bool>(
        // 使用 FutureBuilder 来异步获取 `sync_data` 的初始值。
        future: userConfigProvider.getSyncData(),
        builder: (context, snapshot) {
          // 如果 future 完成，则使用其结果；否则使用默认值 false。
          bool enabled = snapshot.data ?? false;
          // 使用 StatefulBuilder 来管理 Switch 的局部状态，避免整个页面重绘。
          return StatefulBuilder(
            builder: (context, setState) {
              return Switch(
                value: enabled,
                onChanged: (bool value) async {
                  // 更新局部UI状态。
                  setState(() => enabled = value);
                  // 将新值持久化到 AppConfig 中。
                  await userConfigProvider.setSyncData(value);
                },
              );
            },
          );
        },
      ),
      // 点击整行可以进入同步记录。
      onTap: () => _showDataSyncPage(languageProvider, userConfigProvider),
    );
  }

  /// 导航到语言包下载/管理页面。
  void _showDataSyncPage(DownloadLanguageProvider languageProvider,
      UserConfigProvider userConfigProvider) async {
    //如果当前不是启用同步状态则不做处理
    bool bUseSync = await userConfigProvider.getSyncData();
    if (!mounted) return;
    if (!bUseSync) {
      //没启用同步则这个点击无效
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        //builder: (context) => const SyncManagementPage(),
        builder: (context) => const DataSyncPage(),
      ),
    );
  }

  /// 构建主题切换入口。
  Widget _buildSettingSectionCurrentTheme(
    BuildContext context,
    ThemeProvider themeProvider,
    DownloadLanguageProvider languageProvider,
    UserConfigProvider userConfigProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('current_theme')),
      trailing: const Icon(Icons.arrow_forward_ios),
      onTap: () => showThemeSelectionDialog(
        context,
        themeProvider,
        languageProvider,
        userConfigProvider,
      ),
    );
  }

  /// 构建设备数量设置下拉菜单。
  Widget _buildSettingSectionDeviceQtySetting(
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider languageProvider,
    UserConfigProvider userConfigProvider,
  ) {
    // 定义下拉菜单的选项。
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
        'value': -1, // -1 代表不限制。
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
              value: _deviceQuantity, // 使用 state 变量作为当前值。
              onChanged: (int? newQty) async {
                if (newQty == null) return;
                // 更新UI状态。
                setState(() {
                  _deviceQuantity = newQty;
                });
                // 将新值持久化到 AppConfig。
                await userConfigProvider.setDeviceQuantity(newQty);
              },
              items: deviceQtyOptions.map((Map<String, dynamic> label) {
                return DropdownMenuItem<int>(
                  value: label['value'],
                  child: Text(label['label']),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建“配置设置”入口。
  Widget _buildSettingSectionConfigSetting(
    DownloadLanguageProvider languageProvider,
  ) {
    return ListTile(
      title: Text(languageProvider.translate('config_settings')),
      trailing: const Icon(Icons.arrow_forward_ios),
      onTap: () => _showSettingConfigPage(),
    );
  }

  /// 处理连续点击事件，用于触发隐藏功能。
  void _onTileTap(DownloadLanguageProvider languageProvider) {
    final now = DateTime.now();
    // 如果距离上次点击超过1秒，则重置计数器。
    if (_lastTapTime == null ||
        now.difference(_lastTapTime!) > const Duration(seconds: 1)) {
      _tapCount = 0;
    }
    _lastTapTime = now;
    _tapCount++;

    // 如果连续点击达到10次，则显示URL设置对话框并重置计数器。
    if (_tapCount >= 10) {
      _tapCount = 0;
      showUrlSettingDialog(context, languageProvider);
    }
  }

  /// 处理模拟设备开关的连续点击事件，3秒内点击10次弹出对话框。
  void _onMockDeviceTileTap(DownloadLanguageProvider languageProvider,
      UserConfigProvider userConfigProvider) {
    final now = DateTime.now();
    // 如果距离上次点击超过3秒，则重置计数器。
    if (_mockDeviceLastTapTime == null ||
        now.difference(_mockDeviceLastTapTime!) > const Duration(seconds: 3)) {
      _mockDeviceTapCount = 0;
    }
    _mockDeviceLastTapTime = now;
    _mockDeviceTapCount++;

    // 如果连续点击达到10次，则显示启用模拟设备对话框并重置计数器。
    if (_mockDeviceTapCount >= 10) {
      _mockDeviceTapCount = 0;
      _showEnableMockDeviceDialog(languageProvider, userConfigProvider);
    }
  }

  /// 显示启用模拟设备对话框。
  void _showEnableMockDeviceDialog(DownloadLanguageProvider languageProvider,
      UserConfigProvider userConfigProvider) {
    showDialog(
      context: context,
      builder: (context) => EnableMockDeviceDialog(
        languageProvider: languageProvider,
        userConfigProvider: userConfigProvider,
      ),
    );
  }

  /// 导航到语言包下载/管理页面。
  void _showLanguagePacksPage(DownloadLanguageProvider languageProvider) async {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            UpgradeLanguagePage(languageProvider: languageProvider),
      ),
    );
  }

  /// 导航到配置文件更新页面。
  void _showConfigUpgradePage(
    DownloadConfigProvider configProvider,
    DownloadLanguageProvider languageProvider,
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

  /// 导航到配置设置页面。
  void _showSettingConfigPage() async {
    Navigator.of(context).push(
      MaterialPageRoute(
        // 将 multi 管理器实例传递给下一页。
        builder: (context) => SettingConfigPage(multi: widget.multi),
      ),
    );
  }

  /// 构建"其他"部分的UI，包含"关于"和"退出登录"。
  Widget _buildOtherSection(
      UserProvider userProvider,
      DownloadLanguageProvider languageProvider,
      UserConfigProvider userConfigProvider,
      RunningSectionProvider runningSectionProvider) {
    return Card(
      child: Column(
        children: [
          // 数据库调试入口（开发调试用）
          /*
          ListTile(
            leading: const Icon(Icons.storage),
            title: const Text('数据库调试'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _navigateToDatabaseDebug(),
          ),
          const Divider(),
          */
          ListTile(
            leading: const Icon(Icons.info),
            title: Text(languageProvider.translate('about')),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showAboutDialog(languageProvider),
          ),
          /*
          //20260526: 999999999999999
          //暂时先屏蔽这个功能发布版本后再启用
          const Divider(),
          ListTile(
            leading: const Icon(Icons.devices_other),
            title: const Text('设备台账'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DeviceRegistryPage()),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.credit_score),
            title: const Text('激活与支付'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ActivationPaymentPage()),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.dashboard_customize),
            title: const Text('数据看板'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DashboardWebviewPage()),
              );
            },
          ),
          */
          // 仅在用户登录后才显示“退出登录”选项。
          if (userProvider.isLoggedIn) ...[
            const Divider(),
            ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: Text(
                  languageProvider.translate('logout'),
                  style: const TextStyle(color: Colors.red),
                ),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () {
                  if (runningSectionProvider.getIsInspection() == true) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(languageProvider
                              .translate("limit_inspection_logout"))),
                    );
                    return; // 不更新状态、不持久化
                  }
                  _showLogoutDialog(userProvider, languageProvider,
                      userConfigProvider, runningSectionProvider);
                }),
          ],
        ],
      ),
    );
  }

  /// 导航到数据库调试页面。
  /*
  void _navigateToDatabaseDebug() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const DatabaseDebugPage(),
      ),
    );
  }
  */

  /// 导航到登录页面。
  void _navigateToLogin() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => LoginPage(
          onLoginSuccess: () {
            // 定义一个登录成功后的回调函数。
            Navigator.of(context).pop(); // 关闭登录页。
            if (mounted) {
              // 检查 Widget 是否仍在树中，然后调用 setState 刷新UI。
              setState(() {});
            }
          },
        ),
      ),
    );
  }

  /// 显示“关于”对话框。
  void _showAboutDialog(DownloadLanguageProvider languageProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(languageProvider.translate('about')),
        content: Text(
          '${languageProvider.translate('app_name')}\n\n'
          //version 1.1.0.  vvvvvvvvvvvvvvvvvv
          'version:1.1.0\n'
          '${languageProvider.translate('features_desc')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(languageProvider.translate('common.confirm')),
          ),
        ],
      ),
    );
  }

  /// 显示确认退出登录的对话框。
  void _showLogoutDialog(
      UserProvider userProvider,
      DownloadLanguageProvider languageProvider,
      UserConfigProvider userConfigProvider,
      RunningSectionProvider runningSectionProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(languageProvider.translate('confirm_logout')),
        content: Text(languageProvider.translate('logout_message')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(languageProvider.translate('common.cancel')),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              // 调用 UserProvider 的 logout 方法来清除用户信息。
              await userProvider.logout();
              // 切换到“当前用户”的配置作用域
              await applyUserScope();

              // 刷新UI以反映未登录状态。
              if (mounted) {
                setState(() {});
              }
            },
            child: Text(languageProvider.translate('common.confirm')),
          ),
        ],
      ),
    );
  }
}
