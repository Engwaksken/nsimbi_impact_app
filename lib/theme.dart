import 'package:flutter/material.dart';

/// Colours from the existing Android app (res/values/colors.xml).
class Brand {
  static const green = Color(0xFF20D959);
  static const greenDark = Color(0xFF15803D);
  static const greenTint = Color(0xFFE3FBEA);
  static const blue = Color(0xFF12329A);
  static const blueDark = Color(0xFF0B1F66);
  static const blueTint = Color(0xFFE8EDFA);
  static const ink = Color(0xFF0F1B3D);
  static const muted = Color(0xFF5B6785);
  static const line = Color(0xFFE3E8F2);
  static const surface = Color(0xFFF3F7FB);
  static const warning = Color(0xFFB45309);
  static const warningTint = Color(0xFFFFF4E0);
  static const error = Color(0xFFC62828);
}

ThemeData buildTheme() {
  // Blue carries text and buttons (white on #20D959 is too low-contrast to
  // read outdoors); green is the accent, as in the existing app.
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.blue,
    primary: Brand.blue,
    onPrimary: Colors.white,
    secondary: Brand.greenDark,
    onSecondary: Colors.white,
    surface: Colors.white,
    onSurface: Brand.ink,
    error: Brand.error,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, scaffoldBackgroundColor: Brand.surface);
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.blue,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Brand.line),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: const TextStyle(fontSize: 15),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Brand.line),
      ),
    ),
  );
}
