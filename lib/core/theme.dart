import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Light palette from the traveller prototype.
///
/// [primary] is the brand fill (buttons). [primaryText] is the only red used
/// for text and icons on light surfaces. [border] is the control outline;
/// [hair] is the lighter divider.
class ThColors {
  static const background = Color(0xFFD5E3E6);
  static const foreground = Color(0xFF12232A);
  static const primary = Color(0xFFE12E2F);
  static const primaryText = Color(0xFFC4262A);
  static const primaryForeground = Color(0xFFFFFFFF);
  static const onPrimary = primaryForeground;
  static const card = Color(0xFFF4F7F6);
  static const muted = Color(0xFF4A6168);
  static const border = Color(0xFF7A8C91);
  static const hair = Color(0xFFC5D4D8);
  static const error = Color(0xFF9F1239);
  static const errorBackground = Color(0xFFFFF1F2);
  static const success = Color(0xFF1E6B4A);
  static const successBackground = Color(0xFFE3F1EA);
  static const warning = Color(0xFF7A4F00);
  static const warningBackground = Color(0xFFFBF0D9);
  static const highlight = Color(0xFFFFF4D6);
  static const white = Color(0xFFFFFFFF);
  static const black = Color(0xFF000000);
  static const transparent = Color(0x00000000);
  static const teal = Color(0xFF1F6F80);
  static const violet = Color(0xFF5B49B5);
}

/// Spacing, radii and the minimum tap target from the prototype.
class ThSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const minTarget = 44.0;
}

class ThRadius {
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 18.0;
  static const xl = 28.0;
  static const pill = 999.0;
}

/// Semantic tokens screens read from the theme. Values match [ThColors].
class ThSemantic extends ThemeExtension<ThSemantic> {
  const ThSemantic({
    required this.background,
    required this.foreground,
    required this.primary,
    required this.primaryText,
    required this.onPrimary,
    required this.card,
    required this.muted,
    required this.border,
    required this.hair,
    required this.error,
    required this.errorBackground,
    required this.success,
    required this.successBackground,
    required this.warning,
    required this.warningBackground,
    required this.highlight,
  });

  final Color background;
  final Color foreground;
  final Color primary;
  final Color primaryText;
  final Color onPrimary;
  final Color card;
  final Color muted;
  final Color border;
  final Color hair;
  final Color error;
  final Color errorBackground;
  final Color success;
  final Color successBackground;
  final Color warning;
  final Color warningBackground;
  final Color highlight;

  static const light = ThSemantic(
    background: ThColors.background,
    foreground: ThColors.foreground,
    primary: ThColors.primary,
    primaryText: ThColors.primaryText,
    onPrimary: ThColors.onPrimary,
    card: ThColors.card,
    muted: ThColors.muted,
    border: ThColors.border,
    hair: ThColors.hair,
    error: ThColors.error,
    errorBackground: ThColors.errorBackground,
    success: ThColors.success,
    successBackground: ThColors.successBackground,
    warning: ThColors.warning,
    warningBackground: ThColors.warningBackground,
    highlight: ThColors.highlight,
  );

  @override
  ThSemantic copyWith({
    Color? background,
    Color? foreground,
    Color? primary,
    Color? primaryText,
    Color? onPrimary,
    Color? card,
    Color? muted,
    Color? border,
    Color? hair,
    Color? error,
    Color? errorBackground,
    Color? success,
    Color? successBackground,
    Color? warning,
    Color? warningBackground,
    Color? highlight,
  }) {
    return ThSemantic(
      background: background ?? this.background,
      foreground: foreground ?? this.foreground,
      primary: primary ?? this.primary,
      primaryText: primaryText ?? this.primaryText,
      onPrimary: onPrimary ?? this.onPrimary,
      card: card ?? this.card,
      muted: muted ?? this.muted,
      border: border ?? this.border,
      hair: hair ?? this.hair,
      error: error ?? this.error,
      errorBackground: errorBackground ?? this.errorBackground,
      success: success ?? this.success,
      successBackground: successBackground ?? this.successBackground,
      warning: warning ?? this.warning,
      warningBackground: warningBackground ?? this.warningBackground,
      highlight: highlight ?? this.highlight,
    );
  }

  @override
  ThSemantic lerp(ThemeExtension<ThSemantic>? other, double t) {
    if (other is! ThSemantic) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return ThSemantic(
      background: mix(background, other.background),
      foreground: mix(foreground, other.foreground),
      primary: mix(primary, other.primary),
      primaryText: mix(primaryText, other.primaryText),
      onPrimary: mix(onPrimary, other.onPrimary),
      card: mix(card, other.card),
      muted: mix(muted, other.muted),
      border: mix(border, other.border),
      hair: mix(hair, other.hair),
      error: mix(error, other.error),
      errorBackground: mix(errorBackground, other.errorBackground),
      success: mix(success, other.success),
      successBackground: mix(successBackground, other.successBackground),
      warning: mix(warning, other.warning),
      warningBackground: mix(warningBackground, other.warningBackground),
      highlight: mix(highlight, other.highlight),
    );
  }
}

extension ThSemanticContext on BuildContext {
  ThSemantic get th => Theme.of(this).extension<ThSemantic>() ?? ThSemantic.light;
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

  TextStyle type(double size, FontWeight weight, {Color? color, double height = 1.3, double letterSpacing = 0}) {
    return GoogleFonts.sora(
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color ?? ThColors.foreground,
    );
  }

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: fontFamily,
    extensions: const [ThSemantic.light],
    textTheme: TextTheme(
      displaySmall: type(36, FontWeight.w700, height: 1.15, letterSpacing: -0.6),
      headlineMedium: type(28, FontWeight.w700, height: 1.2, letterSpacing: -0.4),
      headlineSmall: type(24, FontWeight.w700, height: 1.25, letterSpacing: -0.3),
      titleLarge: type(20, FontWeight.w600, height: 1.3),
      titleMedium: type(16, FontWeight.w600, height: 1.35),
      bodyLarge: type(16, FontWeight.w400, height: 1.5),
      bodyMedium: type(14, FontWeight.w400, height: 1.5),
      bodySmall: type(12, FontWeight.w400, height: 1.4, color: ThColors.muted),
      labelLarge: type(14, FontWeight.w600, height: 1.2),
      labelMedium: type(12, FontWeight.w600, height: 1.2, color: ThColors.muted),
    ),
    colorScheme: ColorScheme.light(
      primary: ThColors.primary,
      onPrimary: ThColors.primaryForeground,
      surface: ThColors.card,
      onSurface: ThColors.foreground,
      secondary: ThColors.muted,
      outline: ThColors.border,
      error: ThColors.error,
      onError: ThColors.white,
      surfaceTint: ThColors.transparent,
    ),
    scaffoldBackgroundColor: ThColors.background,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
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
        disabledForegroundColor: ThColors.white.withValues(alpha: 0.85),
        shape: stadium,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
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
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ThColors.foreground,
        shape: stadium,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ThColors.card,
      border: inputBorder(ThColors.border),
      enabledBorder: inputBorder(ThColors.border),
      focusedBorder: inputBorder(ThColors.border, 1.6),
      errorBorder: inputBorder(ThColors.error),
      focusedErrorBorder: inputBorder(ThColors.error, 1.6),
      labelStyle: const TextStyle(color: ThColors.muted),
      floatingLabelStyle: const TextStyle(
        color: ThColors.primaryText,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TextStyle(color: ThColors.muted.withValues(alpha: 0.7)),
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
      labelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: ThColors.foreground,
      ),
      secondaryLabelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: ThColors.white,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ThColors.foreground,
      contentTextStyle: TextStyle(fontFamily: fontFamily, color: ThColors.white),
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
    dividerTheme: const DividerThemeData(color: ThColors.hair, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: ThColors.primary,
      linearTrackColor: ThColors.hair,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: ThColors.foreground,
      unselectedLabelColor: ThColors.muted,
      indicatorColor: ThColors.primary,
      dividerColor: ThColors.border,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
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
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? ThColors.primaryText : ThColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? ThColors.primaryText : ThColors.muted,
          size: selected ? 26 : 24,
        );
      }),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: ThColors.card,
      selectedItemColor: ThColors.primaryText,
      unselectedItemColor: ThColors.muted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
    ),
  );
}
