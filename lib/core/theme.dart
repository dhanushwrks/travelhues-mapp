import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Light palette mirrored from travelhues-app globals.
class ThColors {
  static const background = Color(0xFFD5E3E6);
  static const foreground = Color(0xFF12232A);
  static const primary = Color(0xFFE12E2F);
  static const primaryForeground = Color(0xFFFFFFFF);
  static const card = Color(0xFFF4F7F6);
  static const muted = Color(0xFF4A6168);
  static const border = Color(0xFFC5D4D8);
}

ThemeData buildTravelhuesTheme() {
  final fontFamily = GoogleFonts.sora().fontFamily;

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: fontFamily,
    colorScheme: ColorScheme.light(
      primary: ThColors.primary,
      onPrimary: ThColors.primaryForeground,
      surface: ThColors.card,
      onSurface: ThColors.foreground,
      secondary: ThColors.muted,
      outline: ThColors.border,
    ),
    scaffoldBackgroundColor: ThColors.background,
    appBarTheme: AppBarTheme(
      backgroundColor: ThColors.background,
      foregroundColor: ThColors.foreground,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: ThColors.foreground,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ThColors.primary,
        foregroundColor: ThColors.primaryForeground,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ThColors.foreground,
        side: const BorderSide(color: ThColors.border),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ThColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: ThColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: ThColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: ThColors.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    cardTheme: CardThemeData(
      color: ThColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: ThColors.card,
      selectedItemColor: ThColors.primary,
      unselectedItemColor: ThColors.muted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
    ),
  );
}
