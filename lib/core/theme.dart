import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../shared/hue/hue_kit.dart';

/// The palette of the older screens, mirrored from travelhues-app globals. The
/// same looks as [Hue]: words turn light in the dark, so white words go on
/// [primary] or [panel], never on [foreground].
class ThColors {
  static Color get background =>
      Hue.dark ? Hue.ground : const Color(0xFFD5E3E6);
  static Color get foreground => Hue.ink;
  static Color get card => Hue.dark ? Hue.white : const Color(0xFFF4F7F6);
  static Color get muted => Hue.muted;
  static Color get border => Hue.dark ? Hue.line : const Color(0xFFC5D4D8);
  static Color get panel => Hue.panel;
  static const primary = Hue.brand;
  static const primaryForeground = Color(0xFFFFFFFF);

  /// [primary] for words, icons and thin lines.
  static Color get accent => Hue.dark ? Hue.link : primary;
}

/// Soft elevation shared by cards, sheets and floating bars.
class ThShadows {
  static const _shade = Color(0xFF12232A);

  static List<BoxShadow> get soft => [
    BoxShadow(
      color: _shade.withValues(alpha: 0.05),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: _shade.withValues(alpha: 0.07),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> get lifted => [
    BoxShadow(
      color: _shade.withValues(alpha: 0.06),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
    BoxShadow(
      color: _shade.withValues(alpha: 0.14),
      blurRadius: 36,
      offset: const Offset(0, 16),
    ),
  ];
}

/// In the look [Hue.dark] says.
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
    brightness: Hue.dark ? Brightness.dark : Brightness.light,
    fontFamily: fontFamily,
    colorScheme: (Hue.dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
      primary: ThColors.primary,
      onPrimary: ThColors.primaryForeground,
      surface: ThColors.card,
      onSurface: ThColors.foreground,
      onSurfaceVariant: ThColors.muted,
      onSecondary: Hue.white,
      error: ThColors.accent,
      surfaceContainerHighest: Hue.sand,
      surfaceContainerHigh: Hue.white,
      surfaceContainer: Hue.white,
      surfaceContainerLow: Hue.white,
      inverseSurface: Hue.panel,
      onInverseSurface: Colors.white,
      secondary: ThColors.muted,
      outline: ThColors.border,
      surfaceTint: Colors.transparent,
    ),
    scaffoldBackgroundColor: ThColors.background,
    splashFactory: InkSparkle.splashFactory,
    // Same colours as the Hue screens; the default range band was dark on dark.
    datePickerTheme: DatePickerThemeData(
      backgroundColor: Hue.ground,
      headerForegroundColor: Hue.ink,
      rangePickerBackgroundColor: Hue.ground,
      rangePickerHeaderForegroundColor: Hue.ink,
      rangeSelectionBackgroundColor: Hue.brandSoft,
      dayForegroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Colors.white,
        WidgetState.disabled: Hue.faint,
        WidgetState.any: Hue.ink,
      }),
      dayBackgroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Hue.brand,
      }),
      todayForegroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Colors.white,
        WidgetState.disabled: Hue.faint,
        WidgetState.any: ThColors.accent,
      }),
      todayBackgroundColor: WidgetStateProperty.fromMap({
        WidgetState.selected: Hue.brand,
      }),
      todayBorder: BorderSide(color: Hue.brand),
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
        side: BorderSide(color: ThColors.border),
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
        color: ThColors.accent,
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
      side: BorderSide(color: ThColors.border),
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
      backgroundColor: ThColors.panel,
      contentTextStyle: TextStyle(fontFamily: fontFamily, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    bottomSheetTheme: BottomSheetThemeData(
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
    dividerTheme: DividerThemeData(color: ThColors.border, space: 1),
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
          color: selected ? ThColors.accent : ThColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? ThColors.accent : ThColors.muted,
          size: selected ? 26 : 24,
        );
      }),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      selectedLabelStyle: TextStyle(fontFamily: fontFamily),
      unselectedLabelStyle: TextStyle(fontFamily: fontFamily),
      backgroundColor: ThColors.card,
      selectedItemColor: ThColors.accent,
      unselectedItemColor: ThColors.muted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
    ),
  );
}
