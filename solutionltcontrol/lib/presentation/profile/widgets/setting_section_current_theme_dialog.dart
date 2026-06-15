import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';

import '../../../config/app_theme.dart';
import '../../../config/download_language_provider.dart';
import '../../../config/theme_provider.dart';

/// 显示主题选择对话框。
void showThemeSelectionDialog(
  BuildContext context,
  ThemeProvider themeProvider,
  DownloadLanguageProvider languageProvider,
  UserConfigProvider userConfigProvider,
) {
  showDialog(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        title: Text(languageProvider.translate('theme_settings')),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true, // 使 ListView 的高度适应其内容。
            itemCount: AppThemes.themes.length,
            itemBuilder: (context, index) {
              final theme = AppThemes.themes[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.scaffoldBackgroundColor,
                ),
                title: Text(
                  // 尝试从语言包获取主题名称，如果失败则使用默认名称。
                  languageProvider.translate('theme_${index + 1}'),
                ),
                // 如果是当前主题，则显示一个勾选标记。
                trailing: themeProvider.themeIndex == index
                    ? const Icon(Icons.check, color: Colors.green)
                    : null,
                onTap: () async {
                  // 将选择的主题索引持久化。
                  await userConfigProvider.setThemeIndex(index);
                  // 更新 ThemeProvider 以应用新主题。
                  themeProvider.setTheme(index);
                  if (context.mounted) {
                    Navigator.of(context).pop(); // 关闭对话框。
                  }
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(languageProvider.translate('common.cancel')),
          ),
        ],
      );
    },
  );
}
