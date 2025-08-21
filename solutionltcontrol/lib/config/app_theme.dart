import 'package:flutter/material.dart';

class AppThemes {
  static ThemeData _makeTheme({
    required bool dark,
    required Color seed,
    Color? scaffoldBg,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: dark ? Brightness.dark : Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          scaffoldBg ??
          (dark ? const Color(0xFF0F172A) : const Color(0xFFF5F7FA)),
      cardColor: scheme.surface,
      dividerColor: scheme.outline.withOpacity(0.3),
      textTheme: (dark ? ThemeData.dark() : ThemeData.light()).textTheme,
    );
  }

  /// 预设的主题列表
  static final List<ThemeData> themes = [
    // 科技蓝 (深色)
    _makeTheme(
      dark: true,
      seed: const Color(0xFF3B82F6),
      scaffoldBg: const Color(0xFF0F172A),
    ),
    // 清新绿 (浅色)
    _makeTheme(
      dark: false,
      seed: const Color(0xFF10B981),
      scaffoldBg: const Color(0xFFF0FFF4),
    ),
    // 暖日落红 (深色)
    _makeTheme(
      dark: true,
      seed: const Color(0xFFFF5A5F),
      scaffoldBg: const Color(0xFF1C0F0F),
    ),
    // 优雅紫 (浅色)
    _makeTheme(
      dark: false,
      seed: const Color(0xFF7C3AED),
      scaffoldBg: const Color(0xFFF6F0FF),
    ),
  ];
}
