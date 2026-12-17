import 'package:flutter/material.dart';

class AppTheme {
  static const Color emerald = Color(0xFF10B981);
  static const Color coral = Color(0xFFEF4444);
  static const Color cobalt = Color(0xFF3B82F6);
  static const Color amber = Color(0xFFF59E0B);

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: emerald,
      onPrimary: Color(0xFF041C12),
      secondary: cobalt,
      onSecondary: Colors.white,
      error: coral,
      onError: Colors.white,
      surface: Color(0xFF0D1117),
      onSurface: Color(0xFFF1F5F9),
      surfaceContainerHighest: Color(0xFF18202B),
      outlineVariant: Color(0xFF263140),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF090D12),
      cardTheme: CardThemeData(
        color: const Color(0xFF131922),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFF222C3A)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF090D12),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0D1117),
        indicatorColor: emerald.withValues(alpha: 0.16),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: Color(0xFF059669),
      onPrimary: Colors.white,
      secondary: Color(0xFF2563EB),
      onSecondary: Colors.white,
      error: Color(0xFFDC2626),
      onError: Colors.white,
      surface: Color(0xFFF8FAFC),
      onSurface: Color(0xFF0F172A),
      surfaceContainerHighest: Color(0xFFE2E8F0),
      outlineVariant: Color(0xFFCBD5E1),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF1F5F9),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFF059669).withValues(alpha: 0.14),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }
}
