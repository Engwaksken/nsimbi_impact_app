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
  static const onBlueMuted = Color(0xFFC9D4F5);
  static const inputStroke = Color(0xFFC7D0E3);
  static const orange = Color(0xFFFF9800);
  static const red = Color(0xFFF44336);
}

ThemeData buildTheme() {
  // As in the existing app (styles.xml): blue headers and text, green
  // primary buttons with white bold text (Widget.Nsimbi.Button.Primary).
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
      titleTextStyle: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
    ),
    // Widget.Nsimbi.TextInputLayout: white box, 14dp corners, blue when focused.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      prefixIconColor: Brand.blue,
      suffixIconColor: Brand.muted,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Brand.inputStroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Brand.blue, width: 2),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Brand.line),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    ),
    // Widget.Nsimbi.Button.Primary: green, white bold 16, 16dp corners, 56dp.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.green,
        foregroundColor: Colors.white,
        disabledBackgroundColor: Brand.line,
        disabledForegroundColor: Brand.muted,
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    // btn_outline: blue 1.5dp outline, 14dp corners.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Brand.blue,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: Brand.blue, width: 1.5),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      elevation: 8,
      indicatorColor: Brand.greenTint,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Brand.greenDark : Brand.muted),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? Brand.greenDark : Brand.muted,
        ),
      ),
    ),
    // Choices: white with dark text; the chosen one blue with white text. A
    // label style without a colour leaves the text unreadable on some phones.
    chipTheme: base.chipTheme.copyWith(
      color: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? (s.contains(WidgetState.disabled) ? Brand.muted : Brand.blue)
            : (s.contains(WidgetState.disabled) ? Brand.surface : Colors.white),
      ),
      labelStyle: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : (s.contains(WidgetState.disabled) ? Brand.muted : Brand.ink),
        ),
      ),
      checkmarkColor: Colors.white,
      side: const BorderSide(color: Brand.inputStroke),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.blue : Colors.white),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : Brand.ink),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : Brand.ink),
        side: const WidgetStatePropertyAll(BorderSide(color: Brand.inputStroke)),
      ),
    ),
    // The language menu and other pop-up menus.
    popupMenuTheme: const PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: Brand.ink, fontSize: 16),
      labelTextStyle: WidgetStatePropertyAll(TextStyle(color: Brand.ink, fontSize: 16, fontWeight: FontWeight.w600)),
    ),
    // MaterialCardView in the existing app: white, 20dp corners, elevation 1.
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1,
      shadowColor: const Color(0x220B1F66),
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}
