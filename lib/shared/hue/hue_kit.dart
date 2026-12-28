import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api_client.dart';
import 'hue_motion.dart';
import 'hue_parts.dart';

export 'hue_motion.dart';
export 'hue_parts.dart';

/// The look of the website's landing page (`globals.css` in travelhues-app): a
/// cool light ground, deep teal ink, Sora for everything, outlined cards, and
/// the Travelhues red for what can be tapped. Green only says "done" or "good".
class Hue {
  /// Set by [HueLooks] only, which draws every open page again after it.
  static bool dark = false;

  /// The clock and signs at the top of the phone.
  static SystemUiOverlayStyle get bars =>
      (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
      );

  static Color _of(int light, int night) => Color(dark ? night : light);

  // Grounds and lines.
  static Color get ground => _of(0xFFF4F7F6, 0xFF0F191E);

  /// Cards, fields and round buttons: white, or a step above the dark ground.
  /// For white words on a colour use [Colors.white].
  static Color get white => _of(0xFFFFFFFF, 0xFF19272D);
  static Color get line => _of(0xFFC9D8DB, 0xFF33474F);

  /// The chosen part of a switch: it stands out from its track in both looks.
  static Color get lifted => _of(0xFFFFFFFF, 0xFF435A63);
  static Color get hair => _of(0xFFE5EEEF, 0xFF26373E);
  static Color get sand => _of(0xFFDDE8EA, 0xFF2A3C43);
  static Color get mint => _of(0xFFD8EEE7, 0xFF1D3B34);
  static Color get blush => _of(0xFFFCEDE3, 0xFF3B2B22);
  static Color get brandSoft => _of(0xFFFBE4E3, 0xFF46282B);

  // Words and icons on those. They turn light in the dark, so none of them can
  // be a ground for white words: that is what the fills below are for.
  static Color get ink => _of(0xFF12232A, 0xFFEDF3F3);
  static Color get ink2 => _of(0xFF2E444C, 0xFFC9D6D9);
  static Color get muted => _of(0xFF4A6168, 0xFFA3B6BC);
  static Color get faint => _of(0xFF8CA1A7, 0xFF72878F);
  static Color get green => _of(0xFF1F5A4B, 0xFF8AD2BB);
  static Color get rust => _of(0xFF6B300A, 0xFFF3B78F);
  static Color get orange => _of(0xFFB45309, 0xFFF2A65A);
  static Color get warn => _of(0xFF8F4700, 0xFFF5B06A);
  static Color get clay => _of(0xFFA63D17, 0xFFF29E80);

  /// The website's red, a touch deeper so small words stay easy to read.
  static Color get link => _of(0xFFD4292A, 0xFFFF8B88);

  // Fills that carry white words, in both looks.
  static Color get panel => _of(0xFF12232A, 0xFF2A4049);

  /// A ticked box: the tick in it is white.
  static Color get done => _of(0xFF1F5A4B, 0xFF2C8168);
  static const leaf = Color(0xFF1F5A4B);
  static const brick = Color(0xFFD4292A);
  static const amber = Color(0xFFB45309);
  static const earth = Color(0xFF8F4700);
  static const terracotta = Color(0xFFA63D17);
  static const slate = Color(0xFF2E444C);

  /// The website's red, for buttons and what is chosen.
  static const brand = Color(0xFFE12E2F);

  /// Small words on [panel] and on pictures.
  static const peach = Color(0xFFF4B183);

  static TextStyle display(double size, {Color? color, double height = 1.12}) =>
      GoogleFonts.sora(
        // Sora runs wider than most, so titles are set a little smaller.
        fontSize: size * 0.94,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.02 * size,
        height: height,
        color: color ?? ink,
      );

  static TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
  }) => GoogleFonts.sora(
    fontSize: size * 0.96,
    // The website reads light: regular text, and medium for what stands out.
    fontWeight: switch (weight) {
      FontWeight.w500 => FontWeight.w400,
      FontWeight.w600 => FontWeight.w500,
      FontWeight.w700 || FontWeight.w800 => FontWeight.w600,
      _ => weight,
    },
    // Not the app theme's wider spacing.
    letterSpacing: 0,
    color: color ?? ink,
    height: height,
  );

  static TextStyle label({Color? color}) => GoogleFonts.sora(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    color: color ?? muted,
  );

  static const cardShadow = [
    BoxShadow(color: Color(0x0A12232A), blurRadius: 2, offset: Offset(0, 1)),
  ];

  /// Colours for an item kind: [background, ink, short mark].
  static (Color, Color, String) kind(String kind) {
    switch (kind) {
      case 'Train':
        return (mint, green, 'RAIL');
      case 'Flight':
        return (mint, green, 'FLY');
      case 'Ferry':
        return (mint, green, 'BOAT');
      case 'Stay':
        return (leaf, Colors.white, 'STAY');
      case 'Activity':
        return (blush, rust, 'DO');
      case 'Food':
        return (blush, clay, 'EAT');
      case 'Commute':
        return (hair, ink, 'GO');
      case 'Note':
        return (hair, ink, 'NOTE');
      case 'Place':
        return (hair, ink, 'SEE');
      case 'Buy':
        return (sand, ink2, 'BUY');
      case 'Reel':
        return (panel, peach, 'REEL');
      case 'Tip':
        return (white, muted, 'TIP');
      default:
        return (hair, ink, 'SEE');
    }
  }

  static IconData kindIcon(String kind) => switch (kind) {
    'Train' => Icons.train_rounded,
    'Flight' => Icons.flight_rounded,
    'Ferry' => Icons.directions_boat_rounded,
    'Stay' => Icons.hotel_rounded,
    'Activity' => Icons.local_activity_rounded,
    'Food' => Icons.restaurant_rounded,
    'Commute' => Icons.directions_car_rounded,
    'Taxi' => Icons.local_taxi_rounded,
    'Tuk tuk' => Icons.electric_rickshaw_rounded,
    'Walk' => Icons.directions_walk_rounded,
    'Metro' => Icons.subway_rounded,
    'Bus' => Icons.directions_bus_rounded,
    'Note' => Icons.sticky_note_2_outlined,
    'Buy' => Icons.shopping_bag_outlined,
    'Reel' => Icons.play_circle_outline_rounded,
    'Tip' => Icons.lightbulb_outline_rounded,
    _ => Icons.photo_camera_outlined,
  };
}

/// A bundled stock illustration (`assets/stock/<key>.svg`) or a remote image.
class StockArt extends StatelessWidget {
  const StockArt(
    this.source, {
    super.key,
    this.fit = BoxFit.cover,
    this.fallback,
  });

  /// Shown when a picture does not load, in place of the drawing.
  final Widget? fallback;

  final String source;
  final BoxFit fit;

  static const keys = {
    'krabi',
    'bangkok',
    'bali',
    'japan',
    'halong',
    'lagoon',
    'georgia',
    'dunes',
    'tea',
    'korea',
    'malaysia',
    'nepal',
    'bhutan',
    'mauritius',
    'kazakhstan',
    'macao',
    'hongkong',
    'china',
    'armenia',
    'azerbaijan',
    'srilanka',
    'sakura',
    'songkran',
    'rhododendron',
    'tulips',
    'autumn',
    'lanterns',
    'p1',
    'p2',
    'p3',
  };

  /// Picks a stock key for a place name when nothing else is known.
  static String forPlace(String place) => guess(place) ?? 'dunes';

  /// The same, or null when the name says nothing.
  static String? guess(String place) {
    final p = place.toLowerCase();
    if (p.contains('viet') || p.contains('hanoi') || p.contains('ha long')) {
      return 'halong';
    }
    if (p.contains('japan') || p.contains('kyoto') || p.contains('tokyo')) {
      return 'japan';
    }
    if (p.contains(RegExp('langkawi|perhentian'))) return 'lagoon';
    if (p.contains('cameron')) return 'tea';
    if (p.contains(RegExp('malaysia|kuala|penang|malacca'))) return 'malaysia';
    if (p.contains(RegExp('bali|indonesia|ubud|gili|lombok'))) return 'bali';
    // Before the country: "Krabi Thailand" is a beach, not Bangkok.
    if (p.contains(RegExp(r'krabi|phuket|\bphi phi\b|\bkoh '))) return 'krabi';
    if (p.contains('thai') || p.contains('bangkok')) return 'bangkok';
    if (p.contains('andaman') || p.contains('maldiv')) return 'lagoon';
    if (p.contains('kerala') || p.contains('munnar')) return 'tea';
    if (p.contains(RegExp('nepal|kathmandu|pokhara'))) return 'nepal';
    if (p.contains(RegExp('bhutan|thimphu|punakha'))) return 'bhutan';
    if (p.contains(RegExp('mauritius|fiji'))) return 'mauritius';
    if (p.contains(RegExp('kazakhstan|almaty'))) return 'kazakhstan';
    if (p.contains(RegExp('maca[ou]|taipa|cotai'))) return 'macao';
    if (p.contains(RegExp('hong ?kong|kowloon|lantau'))) return 'hongkong';
    if (p.contains(RegExp('armenia|yerevan'))) return 'armenia';
    if (p.contains(RegExp('azerbaijan|baku'))) return 'azerbaijan';
    if (p.contains(RegExp('georgia|tbilisi|kazbegi'))) return 'georgia';
    if (p.contains(RegExp('sri ?lanka|colombo|sigiriya'))) return 'srilanka';
    // Not Chinatown.
    if (p.contains(RegExp(r'\bchina\b|beijing|shanghai'))) return 'china';
    if (p.contains('korea') || p.contains('seoul')) return 'korea';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final key = source.trim();
    if (keys.contains(key)) {
      return SvgPicture.asset(
        'assets/stock/$key.svg',
        fit: fit,
        width: double.infinity,
        height: double.infinity,
      );
    }
    final url = mediaUrl(key);
    if (url.isEmpty) {
      return SvgPicture.asset(
        'assets/stock/dunes.svg',
        fit: fit,
        width: double.infinity,
        height: double.infinity,
      );
    }
    return CachedNetworkImage(
      imageUrl: url,
      httpHeaders: photoHeaders(url),
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      fadeInDuration: HueMotion.of(context, HueMotion.soft),
      errorWidget: (_, _, _) =>
          fallback ?? SvgPicture.asset('assets/stock/dunes.svg', fit: fit),
    );
  }
}

class HueAvatar extends StatelessWidget {
  const HueAvatar({
    super.key,
    required this.name,
    this.image = '',
    this.size = 44,
    this._color,
  });

  final String name;
  final String image;
  final double size;
  final Color? _color;
  Color get color => _color ?? Hue.leaf;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final letter = ColoredBox(
      color: color,
      child: Center(
        child: Text(
          initial,
          style: Hue.body(
            size * 0.36,
            weight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: image.trim().isEmpty
            ? letter
            : StockArt(image, fallback: letter),
      ),
    );
  }
}

class HueAvatars extends StatelessWidget {
  const HueAvatars({
    super.key,
    required this.people,
    this.size = 28,
    this.max = 3,
  });
  final List<({String name, String image})> people;
  final double size;
  final int max;

  static const _colors = [Hue.leaf, Hue.terracotta, Hue.earth, Hue.slate];

  @override
  Widget build(BuildContext context) {
    final shown = people.take(max).toList();
    final more = people.length - shown.length;
    final step = size * 0.68;
    return Semantics(
      label: people.map((p) => p.name).join(', '),
      child: ExcludeSemantics(
        child: SizedBox(
          width: size + step * (shown.length - 1 + (more > 0 ? 1 : 0)),
          height: size,
          child: Stack(
            children: [
              for (final (i, p) in shown.indexed)
                Positioned(
                  left: step * i,
                  child: _ring(
                    HueAvatar(
                      name: p.name,
                      image: p.image,
                      size: size - 3,
                      color: _colors[i % _colors.length],
                    ),
                  ),
                ),
              if (more > 0)
                Positioned(
                  left: step * shown.length,
                  child: _ring(
                    CircleAvatar(
                      radius: (size - 3) / 2,
                      backgroundColor: Hue.sand,
                      child: Text(
                        '+$more',
                        style: Hue.body(size * 0.34, weight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ring(Widget child) => Container(
    padding: const EdgeInsets.all(1.5),
    decoration: BoxDecoration(color: Hue.white, shape: BoxShape.circle),
    child: child,
  );
}

/// The Travelhues mark: the red square from the brand files.
class HueLogo extends StatelessWidget {
  const HueLogo({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/travelhues-mark.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    semanticLabel: 'Travelhues',
  );
}

/// The mark with the name next to it.
class HueWordmark extends StatelessWidget {
  const HueWordmark({super.key, this.height = 30});
  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
    Hue.dark
        ? 'assets/brand/travelhues-logo-on-dark.png'
        : 'assets/brand/travelhues-logo-transparent.png',
    height: height,
    filterQuality: FilterQuality.medium,
    semanticLabel: 'Travelhues',
  );
}

/// White rounded card.
class HueCard extends StatelessWidget {
  const HueCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this._color,
    this.radius = 22,
    this.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? _color;
  Color get color => _color ?? Hue.white;
  final double radius;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border == null
          ? (color == Hue.white ? BorderSide(color: Hue.line) : BorderSide.none)
          : BorderSide(color: border!, width: 2),
    );
    return HuePress(
      scale: 0.985,
      builder: (_, press) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: color == Hue.white ? Hue.cardShadow : null,
        ),
        child: Material(
          color: color,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: onTap == null
              ? Padding(padding: padding, child: child)
              : InkWell(
                  onTap: onTap,
                  onHighlightChanged: press,
                  child: Padding(padding: padding, child: child),
                ),
        ),
      ),
    );
  }
}

class HueButton extends StatelessWidget {
  const HueButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.secondary = false,
    this.expand = true,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool secondary;
  final bool expand;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(
        Size(expand ? double.infinity : 0, secondary ? 44 : 50),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      ),
      shape: WidgetStatePropertyAll(
        StadiumBorder(
          side: secondary ? BorderSide(color: Hue.line) : BorderSide.none,
        ),
      ),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return secondary ? Hue.white : Hue.brand.withValues(alpha: 0.45);
        }
        return secondary ? Hue.white : Hue.brand;
      }),
      foregroundColor: WidgetStatePropertyAll(
        secondary ? Hue.ink : Colors.white,
      ),
      textStyle: WidgetStatePropertyAll(
        Hue.body(secondary ? 13 : 15, weight: FontWeight.w700),
      ),
      elevation: const WidgetStatePropertyAll(0),
    );
    final child = busy
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: secondary ? Hue.ink : Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 6),
              ],
              // Two lines when the phone's text is large.
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          );
    final enabled = !busy && onPressed != null;
    return HuePress.around(
      enabled: enabled,
      child: FilledButton(
        style: style,
        onPressed: !enabled
            ? null
            : () {
                HapticFeedback.selectionClick();
                onPressed!();
              },
        child: HueSwap(id: busy, duration: HueMotion.quick, child: child),
      ),
    );
  }
}

/// Small pill: the chosen one is red, others white with a hairline.
class HueChip extends StatelessWidget {
  const HueChip(
    this.label, {
    super.key,
    required this.selected,
    required this.onTap,
    this.tick = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Shows a tick in front once chosen, where several can be.
  final bool tick;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: selected ? 1 : 0),
        duration: HueMotion.of(context),
        curve: Curves.easeOut,
        builder: (_, on, _) => Material(
          color: Color.lerp(Hue.white, Hue.brand, on),
          // The colours move here; the border must not follow behind them.
          animationDuration: Duration.zero,
          shape: StadiumBorder(
            side: BorderSide(color: Color.lerp(Hue.line, Hue.brand, on)!),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              // As wide with its tick as without: the others must not move
              // under the finger.
              padding: EdgeInsets.symmetric(
                horizontal: !tick
                    ? 14
                    : selected
                    ? 10
                    : 20,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tick && selected)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    Flexible(
                      child: Text(
                        label,
                        style: Hue.body(
                          13,
                          weight: FontWeight.w600,
                          color: Color.lerp(Hue.ink, Colors.white, on)!,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HueChipWrap extends StatelessWidget {
  const HueChipWrap({
    super.key,
    required this.options,
    required this.isSelected,
    required this.onTap,
  });

  final List<String> options;
  final bool Function(String) isSelected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final o in options)
        HueChip(o, selected: isSelected(o), onTap: () => onTap(o)),
    ],
  );
}

/// Sand track with a white thumb on the current option.
class HueSegment extends StatelessWidget {
  const HueSegment({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.dark = false,
  });

  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final at = options.indexOf(value);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Hue.sand,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Stack(
        children: [
          // The thumb slides to the chosen one.
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: at < 0 ? 0 : 1,
              duration: HueMotion.of(context),
              child: AnimatedAlign(
                alignment: Alignment(
                  options.length < 2 || at < 0
                      ? -1
                      : 2 * at / (options.length - 1) - 1,
                  0,
                ),
                duration: HueMotion.of(context, HueMotion.springy),
                curve: HueMotion.spring,
                child: FractionallySizedBox(
                  widthFactor: 1 / options.length,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: dark && !Hue.dark ? Hue.panel : Hue.lifted,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F12232A),
                          blurRadius: 6,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (i, o) in options.indexed)
                Expanded(
                  child: Semantics(
                    selected: i == at,
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onChanged(o);
                      },
                      child: Container(
                        height: 40,
                        alignment: Alignment.center,
                        child: AnimatedDefaultTextStyle(
                          duration: HueMotion.of(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(
                            13,
                            weight: FontWeight.w700,
                            color: i == at
                                ? (dark ? Colors.white : Hue.ink)
                                : Hue.ink2,
                          ),
                          child: Text(o),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class HueBadge extends StatelessWidget {
  const HueBadge(this.text, {super.key, this._bg, this._fg});
  final String text;
  final Color? _bg;
  Color get bg => _bg ?? Hue.white;
  final Color? _fg;
  Color get fg => _fg ?? Hue.ink;

  @override
  Widget build(BuildContext context) => Container(
    height: 22,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Center(
      widthFactor: 1,
      child: Text(
        text,
        style: Hue.body(11, weight: FontWeight.w700, color: fg),
      ),
    ),
  );
}

class KindMark extends StatelessWidget {
  const KindMark(this.kind, {super.key, this.size = 40, this.text});
  final String kind;
  final double size;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, _) = Hue.kind(kind);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: bg == Hue.white ? Border.all(color: Hue.line) : null,
      ),
      child: text == null
          ? Icon(
              Hue.kindIcon(kind),
              size: size * 0.5,
              color: fg,
              semanticLabel: kind,
            )
          : Text(
              text!,
              style: Hue.body(10, weight: FontWeight.w800, color: fg),
            ),
    );
  }
}

class HueSectionHeader extends StatelessWidget {
  const HueSectionHeader(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.note,
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final String? note;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: Text(title, style: Hue.display(19))),
      if (note != null) Text(note!, style: Hue.body(11, color: Hue.muted)),
      if (action != null)
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            foregroundColor: Hue.link,
          ),
          child: Text(
            action!,
            style: Hue.body(14, weight: FontWeight.w600, color: Hue.link),
          ),
        ),
    ],
  );
}

/// Which card of a swiped row is showing.
class HueDots extends StatelessWidget {
  const HueDots({super.key, required this.count, required this.at});
  final int count;
  final int at;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: HueMotion.of(context),
            curve: HueMotion.curve,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == at ? 20 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == at ? Hue.brand : Hue.faint,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );
}

class HueProgress extends StatelessWidget {
  const HueProgress(
    this.value, {
    super.key,
    this._track,
    this.fill = Hue.brand,
    this.height = 6,
  });
  final double value;
  final Color? _track;
  Color get track => _track ?? Hue.sand;
  final Color fill;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1).toDouble()),
      duration: HueMotion.of(context, const Duration(milliseconds: 420)),
      curve: HueMotion.curve,
      builder: (_, at, _) => LinearProgressIndicator(
        value: at,
        minHeight: height,
        backgroundColor: track,
        color: fill,
      ),
    ),
  );
}

class HueStepper extends StatelessWidget {
  const HueStepper({super.key, required this.steps, required this.current});
  final List<String> steps;
  final int current;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: HueMotion.of(context, HueMotion.soft),
                height: 4,
                decoration: BoxDecoration(
                  color: i <= current ? Hue.brand : Hue.sand,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                steps[i],
                style: Hue.body(
                  12,
                  weight: FontWeight.w700,
                  color: i <= current ? Hue.ink : Hue.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

class HueSwitchRow extends StatelessWidget {
  const HueSwitchRow({
    super.key,
    required this.title,
    this.sub = '',
    required this.value,
    required this.onChanged,
    this.divider = false,
  });
  final String title;
  final String sub;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool divider;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: divider ? Border(top: BorderSide(color: Hue.hair)) : null,
    ),
    child: SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      value: value,
      activeTrackColor: Hue.brand,
      onChanged: onChanged,
      title: Text(title, style: Hue.body(14, weight: FontWeight.w600)),
      subtitle: sub.isEmpty
          ? null
          : Text(sub, style: Hue.body(12, color: Hue.muted)),
    ),
  );
}

/// Counter with − and + buttons.
class HueCounter extends StatelessWidget {
  const HueCounter({
    super.key,
    required this.text,
    required this.onLess,
    required this.onMore,
    this.lessLabel = 'Less',
    this.moreLabel = 'More',
  });
  final String text;
  final VoidCallback? onLess;
  final VoidCallback? onMore;
  final String lessLabel;
  final String moreLabel;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _round(Icons.remove, onLess, lessLabel),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 76),
        child: HueRoll(text, style: Hue.body(14, weight: FontWeight.w700)),
      ),
      _round(Icons.add, onMore, moreLabel),
    ],
  );

  Widget _round(IconData icon, VoidCallback? onTap, String label) => SizedBox(
    width: 44,
    height: 44,
    child: IconButton.outlined(
      tooltip: label,
      onPressed: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap();
            },
      style: IconButton.styleFrom(
        side: BorderSide(color: Hue.line),
        backgroundColor: Hue.white,
      ),
      icon: Icon(icon, size: 18, color: Hue.ink),
    ),
  );
}

/// Page frame: header with a back or brand row, a
/// title, an optional sub line, and a scrolling body.
class HuePage extends StatefulWidget {
  const HuePage({
    super.key,
    required this.title,
    this.sub,
    required this.children,
    this.back = false,
    this.onBack,
    this.actions = const [],
    this.footer,
    this.padding = const EdgeInsets.fromLTRB(20, 6, 20, 120),
    this.onRefresh,
    this.titleScrolls = false,
    this.tab,
    this.gap = 18,
  });

  /// Between two parts. More where each part is a section of its own.
  final double gap;

  /// What the [HueSegment] among [children] shows; the parts under it fade in
  /// when this changes.
  final String? tab;

  /// The title moves away with the page, for long pages.
  final bool titleScrolls;
  final String title;
  final String? sub;
  final List<Widget> children;
  final bool back;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Widget? footer;
  final EdgeInsets padding;
  final Future<void> Function()? onRefresh;

  @override
  State<HuePage> createState() => _HuePageState();
}

class _HuePageState extends State<HuePage> {
  // Only true for the frame a change arrives in, so parts built later by
  // scrolling are simply there.
  bool _loaded = false;
  bool _turned = false;
  Set<Key> _fresh = const {};

  /// Stays while it sinks away.
  Widget? _footer;

  static int _waiting(HuePage page) => page.children
      .where((w) => (w is KeyedSubtree ? w.child : w) is HueLoading)
      .length;

  static Set<Key> _keys(HuePage page) => {
    for (final w in page.children) ?_keyOf(w),
  };

  // A global key can only be used once, and stays on the part itself.
  static Key? _keyOf(Widget w) => w.key is LocalKey ? w.key : null;

  @override
  void didUpdateWidget(HuePage old) {
    super.didUpdateWidget(old);
    _loaded = _waiting(widget) < _waiting(old);
    _turned = widget.tab != old.tab;
    _fresh = _keys(widget).difference(_keys(old));
    if (!_loaded && !_turned && _fresh.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loaded = _turned = false;
      _fresh = const {};
    });
  }

  Widget _part(int i, int segment) {
    final child = widget.children[i];
    final key = _keyOf(child);
    final below = segment >= 0 && i > segment;
    return HueArrive(
      key: key,
      order: i,
      arriving: () => (
        play: _loaded || (_turned && below) || _fresh.contains(key),
        always: _turned && below,
      ),
      child: child,
    );
  }

  /// The buttons at the bottom rise in when there is something to do, and sink
  /// away again after.
  Widget _foot(BuildContext context) {
    final open = widget.footer != null;
    _footer = widget.footer ?? _footer;
    return AnimatedContainer(
      key: const Key('page-foot'),
      duration: HueMotion.of(context, HueMotion.soft),
      decoration: BoxDecoration(
        color: Hue.ground,
        boxShadow: [
          BoxShadow(
            // Without buttons the bar has no height, but its shadow would show.
            color: open ? const Color(0x3312232A) : const Color(0x0012232A),
            blurRadius: 18,
            offset: const Offset(0, -10),
            spreadRadius: -14,
          ),
        ],
      ),
      child: HueFold(
        open: open,
        child: IgnorePointer(
          ignoring: !open,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              12 + MediaQuery.paddingOf(context).bottom,
            ),
            child: _footer,
          ),
        ),
      ),
    );
  }

  List<Widget> get _title => [
    HueSwap(
      id: widget.title,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(widget.title, style: Hue.display(27)),
      ),
    ),
    if (widget.sub != null && widget.sub!.isNotEmpty) ...[
      const SizedBox(height: 4),
      Text(widget.sub!, style: Hue.body(13, color: Hue.muted, height: 1.4)),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final segment = widget.children.indexWhere((w) => w is HueSegment);
    Widget list = ListView(
      padding: widget.footer == null
          ? widget.padding
          : widget.padding.copyWith(bottom: 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (widget.titleScrolls && widget.title.isNotEmpty) ...[
          ..._title,
          const SizedBox(height: 14),
        ],
        for (var i = 0; i < widget.children.length; i++) ...[
          if (i > 0) SizedBox(height: widget.gap),
          _part(i, segment),
        ],
      ],
    );
    if (widget.onRefresh != null) {
      list = RefreshIndicator(
        color: Hue.brand,
        onRefresh: widget.onRefresh!,
        child: list,
      );
    }
    return Scaffold(
      backgroundColor: Hue.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        if (widget.back)
                          HueRoundButton(
                            icon: Icons.arrow_back_ios_new_rounded,
                            label: 'Back',
                            onTap:
                                widget.onBack ??
                                () => context.canPop()
                                    ? context.pop()
                                    : context.go('/'),
                          )
                        else
                          // Gives way to the buttons on a small phone.
                          const Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: HueWordmark(),
                              ),
                            ),
                          ),
                        if (widget.back) const Spacer(),
                        ...widget.actions,
                      ],
                    ),
                  ),
                  if (!widget.titleScrolls) ...[
                    const SizedBox(height: 14),
                    ..._title,
                  ],
                ],
              ),
            ),
            Expanded(child: list),
            _foot(context),
          ],
        ),
      ),
    );
  }
}

class HueRoundButton extends StatelessWidget {
  const HueRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.dark = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int? badge;
  final bool dark;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        HuePress(
          scale: 0.92,
          builder: (_, press) => Material(
            color: dark ? Hue.panel : Hue.white,
            shape: const CircleBorder(),
            elevation: 0.5,
            shadowColor: const Color(0x2212232A),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              onHighlightChanged: press,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  icon,
                  size: 20,
                  color: dark ? Colors.white : Hue.ink,
                ),
              ),
            ),
          ),
        ),
        if (badge != null && badge! > 0)
          Positioned(
            top: -3,
            right: -3,
            child: HuePop(
              value: badge!,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Hue.orange,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$badge',
                  style: Hue.body(
                    10,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Bottom sheet in the mock's style: title, sub line, scrolling body.
Future<T?> showHueSheet<T>(
  BuildContext context, {
  required String title,
  String sub = '',
  required Widget Function(BuildContext context, StateSetter setState) builder,

  /// Beside Close, such as a heart to save it.
  Widget? mark,

  /// Stays in reach while the body scrolls.
  Widget Function(BuildContext context)? footer,
}) {
  return showModalBottomSheet<T>(
    // Over the bar at the bottom, not above it.
    useRootNavigator: true,
    // The kit draws its own handle; the app theme would add a second.
    showDragHandle: false,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Hue.ground,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 320),
      reverseDuration: Duration(milliseconds: 220),
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setState) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Hue.line,
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 8, 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: Hue.display(21)),
                          if (sub.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                sub,
                                style: Hue.body(13, color: Hue.muted),
                              ),
                            ),
                        ],
                      ),
                    ),
                    ?mark,
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: Icon(Icons.close_rounded, color: Hue.ink),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: builder(context, setState),
                ),
              ),
              if (footer != null)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                    child: footer(context),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A short message. With [action] (such as Undo) it stays a little longer.
void hueToast(
  BuildContext context,
  String message, {
  String? action,
  VoidCallback? onAction,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Hue.panel,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      duration: Duration(seconds: action == null ? 3 : 6),
      persist: false,
      // The button stays beside the words unless it is really wide.
      actionOverflowThreshold: 0.4,
      action: action == null
          ? null
          : SnackBarAction(
              label: action,
              textColor: Hue.peach,
              onPressed: onAction ?? () {},
            ),
      content: Text(
        message,
        style: Hue.body(13, weight: FontWeight.w600, color: Colors.white),
      ),
    ),
  );
}

/// A dio error as one readable line.
String hueError(Object error) {
  final text = error.toString();
  final match = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(text);
  if (match != null) return match.group(1)!;
  try {
    final dynamic e = error;
    final data = e.response?.data;
    if (data is Map && data['message'] is String) {
      return data['message'] as String;
    }
    if (data is Map && data['message'] is List) {
      return (data['message'] as List).join(', ');
    }
  } catch (_) {}
  // Nothing came back at all.
  if (RegExp(r'connection ?(error|timeout|took)').hasMatch(text)) {
    return 'No connection. Try again when you are online.';
  }
  return 'Something went wrong. Try again.';
}

class HueError extends StatelessWidget {
  const HueError({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('This did not load', style: Hue.body(15, weight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(hueError(error), style: Hue.body(13, color: Hue.muted)),
        const SizedBox(height: 12),
        HueButton(
          'Try again',
          secondary: true,
          expand: false,
          onPressed: onRetry,
        ),
      ],
    ),
  );
}

/// The shape of what is on its way: a row when low, a picture with two lines
/// under it when there is room. A light passes over it.
class HueLoading extends StatefulWidget {
  const HueLoading({super.key, this.height = 160});
  final double height;

  @override
  State<HueLoading> createState() => _HueLoadingState();
}

class _HueLoadingState extends State<HueLoading>
    with SingleTickerProviderStateMixin {
  late final _light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HueMotion.still(context)) {
      _light.value = 0;
    } else if (!_light.isAnimating) {
      _light.repeat();
    }
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _LoadingPainter(_light),
        child: SizedBox(height: widget.height, width: double.infinity),
      ),
    ),
  );
}

class _LoadingPainter extends CustomPainter {
  _LoadingPainter(this.light) : super(repaint: light);
  final Animation<double> light;
  final bool dark = Hue.dark;

  @override
  void paint(Canvas canvas, Size size) {
    final (w, h) = (size.width, size.height);
    final card = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(22),
    );
    canvas.drawRRect(card, Paint()..color = Hue.white);
    canvas.drawRRect(
      card.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Hue.hair,
    );
    // Well past both sides, so the light is gone for a moment.
    final x = w * (light.value * 2.6 - 0.8);
    final fill = Paint()
      ..shader = LinearGradient(
        colors: [Hue.hair, Hue.dark ? Hue.line : Hue.ground, Hue.hair],
      ).createShader(Rect.fromLTWH(x - w * 0.3, 0, w * 0.6, h));
    void bar(double left, double top, double width, double height, double r) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, top, width, height),
            Radius.circular(r),
          ),
          fill,
        );
    if (h < 150) {
      final side = (h - 28).clamp(16.0, 56.0);
      final top = (h - side) / 2;
      bar(16, top, side, side, 12);
      final left = 16 + side + 14;
      bar(left, h / 2 - 13, (w - left) * 0.6, 11, 6);
      bar(left, h / 2 + 5, (w - left) * 0.4, 9, 5);
      return;
    }
    canvas.save();
    canvas.clipRRect(card);
    bar(0, 0, w, h - 74, 0);
    canvas.restore();
    bar(16, h - 56, w * 0.55, 13, 7);
    bar(16, h - 32, w * 0.35, 10, 5);
  }

  @override
  bool shouldRepaint(_LoadingPainter old) =>
      old.light != light || old.dark != dark;
}
