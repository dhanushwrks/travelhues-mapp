import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../shared/hue/hue_motion.dart';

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

/// Soft elevation shared by cards, sheets and floating bars.
class ThShadows {
  static List<BoxShadow> soft = [
    BoxShadow(
      color: ThColors.foreground.withValues(alpha: 0.05),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: ThColors.foreground.withValues(alpha: 0.07),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> lifted = [
    BoxShadow(
      color: ThColors.foreground.withValues(alpha: 0.06),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
    BoxShadow(
      color: ThColors.foreground.withValues(alpha: 0.14),
      blurRadius: 36,
      offset: const Offset(0, 16),
    ),
  ];
}

ThemeData buildTravelhuesTheme() {
  final fontFamily = GoogleFonts.sora().fontFamily;
  const stadium = StadiumBorder();

  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: color, width: width),
      );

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
      surfaceTint: Colors.transparent,
    ),
    scaffoldBackgroundColor: ThColors.background,
    splashFactory: InkSparkle.splashFactory,
    // Same colours as the Hue screens; the default range band was dark on dark.
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: Color(0xFFF4F7F6),
      headerForegroundColor: Color(0xFF12232A),
      rangePickerBackgroundColor: Color(0xFFF4F7F6),
      rangePickerHeaderForegroundColor: Color(0xFF12232A),
      rangeSelectionBackgroundColor: Color(0xFFFBE4E3),
      dayForegroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Colors.white,
        WidgetState.disabled: Color(0xFF8CA1A7),
        WidgetState.any: Color(0xFF12232A),
      }),
      dayBackgroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Color(0xFFE12E2F),
      }),
      todayForegroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Colors.white,
        WidgetState.disabled: Color(0xFF8CA1A7),
        WidgetState.any: Color(0xFFE12E2F),
      }),
      todayBackgroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Color(0xFFE12E2F),
      }),
      todayBorder: BorderSide(color: Color(0xFFE12E2F)),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: SoftPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: ThColors.background,
      foregroundColor: ThColors.foreground,
      elevation: 0,
      scrolledUnderElevation: 0,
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
        disabledBackgroundColor: ThColors.primary.withValues(alpha: 0.45),
        disabledForegroundColor: Colors.white.withValues(alpha: 0.85),
        shape: stadium,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
        animationDuration: const Duration(milliseconds: 200),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ThColors.foreground,
        side: const BorderSide(color: ThColors.border),
        shape: stadium,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ThColors.foreground,
        shape: stadium,
        textStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ThColors.card,
      border: inputBorder(ThColors.border),
      enabledBorder: inputBorder(ThColors.border),
      focusedBorder: inputBorder(ThColors.primary, 1.6),
      errorBorder: inputBorder(ThColors.primary),
      focusedErrorBorder: inputBorder(ThColors.primary, 1.6),
      labelStyle: TextStyle(fontFamily: fontFamily, color: ThColors.muted),
      floatingLabelStyle: TextStyle(
        fontFamily: fontFamily,
        color: ThColors.primary,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TextStyle(
        fontFamily: fontFamily,
        color: ThColors.muted.withValues(alpha: 0.7),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: ThColors.primary,
      selectionColor: ThColors.primary.withValues(alpha: 0.2),
      selectionHandleColor: ThColors.primary,
    ),
    cardTheme: CardThemeData(
      color: ThColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: ThColors.card,
      selectedColor: ThColors.primary,
      disabledColor: ThColors.border,
      side: const BorderSide(color: ThColors.border),
      shape: stadium,
      showCheckmark: false,
      labelStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: ThColors.foreground,
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ThColors.foreground,
      contentTextStyle: TextStyle(fontFamily: fontFamily, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: ThColors.card,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ThColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    dividerTheme: const DividerThemeData(color: ThColors.border, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: ThColors.primary,
      linearTrackColor: Color(0x33FFFFFF),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: ThColors.foreground,
      unselectedLabelColor: ThColors.muted,
      indicatorColor: ThColors.primary,
      dividerColor: ThColors.border,
      labelStyle: TextStyle(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w600,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: ThColors.card,
      indicatorColor: ThColors.primary.withValues(alpha: 0.12),
      elevation: 0,
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: fontFamily,
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? ThColors.primary : ThColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? ThColors.primary : ThColors.muted,
          size: selected ? 26 : 24,
        );
      }),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      selectedLabelStyle: TextStyle(fontFamily: fontFamily),
      unselectedLabelStyle: TextStyle(fontFamily: fontFamily),
      backgroundColor: ThColors.card,
      selectedItemColor: ThColors.primary,
      unselectedItemColor: ThColors.muted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
    ),
  );
}
