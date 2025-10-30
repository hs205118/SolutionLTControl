import 'package:flutter/material.dart';
import '../../../config/theme_provider.dart';
import '../../../config/app_theme.dart';
//import 'main.dart';

class SettingsPage extends StatelessWidget {
  final ThemeProvider themeProvider;
  const SettingsPage({Key? key, required this.themeProvider}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("选择主题")),
      body: ListView.builder(
        itemCount: AppThemes.themes.length,
        itemBuilder: (context, index) {
          final theme = AppThemes.themes[index];
          final scheme = theme.colorScheme;
          return ListTile(
            leading: CircleAvatar(backgroundColor: scheme.primary),
            title: Text("主题 ${index + 1}"),
            trailing: themeProvider.themeIndex == index
                ? const Icon(Icons.check, color: Colors.green)
                : null,
            onTap: () {
              themeProvider.setTheme(index);
              //Navigator.pop(context); // 切换后返回
            },
          );
        },
      ),
    );
  }
}
