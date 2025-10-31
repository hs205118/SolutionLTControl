import 'package:flutter/material.dart';

import '../../../config/app_config.dart';
import '../../../config/app_theme.dart';
import '../../../config/language_provider.dart';
import '../../../config/theme_provider.dart';
import '../../../error_app.dart';

/// 显示主题选择对话框。
void showThemeSelectionDialog(
  BuildContext context,
  ThemeProvider themeProvider,
  LanguageProvider languageProvider,
) {
  showDialog(
    context: context,
    builder: (BuildContext context) {
      // 隐藏彩蛋计数：5 秒内点击超过 10 次触发
      int _titleTapCount = 0;
      DateTime? _windowStart;

      return AlertDialog(
        title: GestureDetector(
          // 目的：捕获点击标题的次数，在 5 秒窗口内超过 10 次则跳转到 ErrorApp
          onTap: () {
            final now = DateTime.now();
            // 若无窗口或已超出 5 秒，重置窗口与计数
            if (_windowStart == null ||
                now.difference(_windowStart!) > const Duration(seconds: 5)) {
              _windowStart = now;
              _titleTapCount = 1;
            } else {
              _titleTapCount++;
            }

            // 超过 10 次（第 11 次起）触发彩蛋
            if (_titleTapCount > 10) {
              // 先关闭当前对话框
              Navigator.of(context, rootNavigator: true).pop();

              // 下一帧再跳转，避免与 pop 冲突
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) => const ErrorApp(error: 'Logger'),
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
              final scheme = theme.colorScheme;
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.scaffoldBackgroundColor,
                ),
                title: Text(
                  // 尝试从语言包获取主题名称，如果失败则使用默认名称。
                  languageProvider.translate('theme_${index + 1}') ??
                      "${languageProvider.translate('theme')} ${index + 1}",
                ),
                // 如果是当前主题，则显示一个勾选标记。
                trailing: themeProvider.themeIndex == index
                    ? const Icon(Icons.check, color: Colors.green)
                    : null,
                onTap: () async {
                  // 将选择的主题索引持久化。
                  await AppConfig.instance.setThemeIndex(index);
                  // 更新 ThemeProvider 以应用新主题。
                  themeProvider.setTheme(index);
                  Navigator.of(context).pop(); // 关闭对话框。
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
