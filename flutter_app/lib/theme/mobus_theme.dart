import 'package:flutter/material.dart';

class MobusColors {
  static const Color red = Color(0xFFE00000);
  static const Color redDark = Color(0xFFB80000);
  static const Color bgDark = Color(0xFF09090B);
  static const Color surfaceDark = Color(0xFF141418);
  static const Color cardDark = Color(0xFF1C1C22);
  static const Color borderDark = Color(0xFF2B2B33);
  static const Color bgLight = Color(0xFFF6F6F7);
  static const Color ok = Color(0xFF16A34A);
  static const Color warn = Color(0xFFD97706);
  static const Color info = Color(0xFF2563EB);
}

class MobusTheme {
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: MobusColors.bgLight,
      colorScheme: ColorScheme.fromSeed(
        seedColor: MobusColors.red,
        primary: MobusColors.red,
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: MobusColors.bgDark,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: MobusColors.red,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: MobusColors.bgDark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: MobusColors.red,
        primary: MobusColors.red,
        surface: MobusColors.surfaceDark,
        brightness: Brightness.dark,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: MobusColors.surfaceDark,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: MobusColors.cardDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: MobusColors.borderDark),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: MobusColors.red,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
