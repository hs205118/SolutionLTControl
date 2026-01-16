import 'package:flutter/material.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';

import '../../../config/app_theme.dart';
import '../../../config/download_language_provider.dart';
import '../../../config/theme_provider.dart';
import '../../../error_app.dart';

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
      // 隐藏彩蛋计数：5 秒内点击超过 10 次触发
      int titleTapCount = 0;
      DateTime? windowStart;

      return AlertDialog(
        title: GestureDetector(
          // 目的：捕获点击标题的次数，在 5 秒窗口内超过 10 次则跳转到 ErrorApp
          onTap: () {
            final now = DateTime.now();
            // 若无窗口或已超出 5 秒，重置窗口与计数
            if (windowStart == null ||
                now.difference(windowStart!) > const Duration(seconds: 5)) {
              windowStart = now;
              titleTapCount = 1;
            } else {
              titleTapCount++;
            }

            // 超过 10 次（第 11 次起）触发彩蛋
            if (titleTapCount > 10) {
              // 先关闭当前对话框
              Navigator.of(context, rootNavigator: true).pop();

              // 下一帧再跳转，避免与 pop 冲突
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        ErrorApp(error: languageProvider.translate('logger')),
                  ),
                );
              });
            }
          },
          child: Text(languageProvider.translate('theme_settings')),
        ),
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
