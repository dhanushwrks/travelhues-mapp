import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../shared/hue/hue_kit.dart';

/// Dresses the shared form fields (names, passwords, country picker) in the
/// new look, so the profile pages do not need fields of their own.
class HueFormTheme extends StatelessWidget {
  const HueFormTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final family = GoogleFonts.sora().fontFamily;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );
    final theme = base.copyWith(
      colorScheme: base.colorScheme.copyWith(primary: Hue.brand),
      textTheme: base.textTheme.apply(
        fontFamily: family,
        bodyColor: Hue.ink,
        displayColor: Hue.ink,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Hue.white,
        outlineBorder: const BorderSide(color: Hue.line),
        border: border(Hue.line),
        enabledBorder: border(Hue.line),
        focusedBorder: border(Hue.brand, 1.6),
        labelStyle: Hue.body(15, color: Hue.muted),
        floatingLabelStyle: Hue.body(
          14,
          weight: FontWeight.w600,
          color: Hue.link,
        ),
        hintStyle: Hue.body(15, color: Hue.muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: Hue.link,
          textStyle: Hue.body(14, weight: FontWeight.w700),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Hue.brand,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: const StadiumBorder(),
          textStyle: Hue.body(15, weight: FontWeight.w700),
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: Hue.brand,
        selectionHandleColor: Hue.brand,
        selectionColor: Hue.brandSoft,
      ),
    );
    return Theme(
      data: theme,
      child: DefaultTextStyle.merge(
        style: TextStyle(fontFamily: family, color: Hue.ink),
        child: child,
      ),
    );
  }
}

/// A titled white card of rows.
class HueGroup extends StatelessWidget {
  const HueGroup({super.key, this.title = '', required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (title.isNotEmpty) ...[
        Text(title, style: Hue.body(15, weight: FontWeight.w700)),
        const SizedBox(height: 8),
      ],
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(
          children: [
            for (final (i, c) in children.indexed)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : const Border(top: BorderSide(color: Hue.hair)),
                ),
                child: c,
              ),
          ],
        ),
      ),
    ],
  );
}

/// One setting: what it is, and what it is set to.
class HueRow extends StatelessWidget {
  const HueRow({
    super.key,
    required this.icon,
    required this.title,
    this.value = '',
    this.sub = '',
    this.onTap,
    this.warn = false,
  });
  final IconData icon;
  final String title;
  final String value;
  final String sub;
  final VoidCallback? onTap;
  final bool warn;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 22, color: warn ? Hue.warn : Hue.link),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Hue.body(
                      15,
                      weight: FontWeight.w600,
                      color: warn ? Hue.warn : Hue.ink,
                    ),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      style: Hue.body(13, color: Hue.muted, height: 1.35),
                    ),
                ],
              ),
            ),
            if (value.isNotEmpty) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.44,
                ),
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: Hue.body(14, color: Hue.ink2),
                ),
              ),
            ],
            if (onTap != null && !warn) ...[
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, color: Hue.muted),
            ],
          ],
        ),
      ),
    ),
  );
}

/// What went wrong, above the button that caused it.
class HueProblem extends StatelessWidget {
  const HueProblem(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 180),
    alignment: Alignment.topCenter,
    child: message.isEmpty
        ? const SizedBox(width: double.infinity)
        : Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: Hue.warn,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: Hue.body(14, color: Hue.warn, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
  );
}

/// The plain ground under sign-in and sign-up, with fields in the same look.
class HueStage extends StatelessWidget {
  const HueStage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => HueFormTheme(
    child: ColoredBox(
      color: Hue.ground,
      child: DefaultTextStyle.merge(style: Hue.body(15), child: child),
    ),
  );
}

/// One thing worth doing next. The whole card is the button.
class HueNote extends StatelessWidget {
  const HueNote({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.blush,
    onTap: onTap,
    child: Row(
      children: [
        Icon(icon, color: Hue.rust),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Hue.body(15, weight: FontWeight.w700, color: Hue.rust),
              ),
              const SizedBox(height: 2),
              Text(sub, style: Hue.body(13, color: Hue.rust, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.chevron_right_rounded, color: Hue.rust),
      ],
    ),
  );
}
