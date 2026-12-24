import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'hue_kit.dart';

/// The bigger parts of the kit: tickets, number strips, empty pages, and the
/// controls that answer to the finger.

/// Two or three numbers side by side, with hairlines between them.
class HueStats extends StatelessWidget {
  const HueStats(this.stats, {super.key});

  /// The number, and what it counts.
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(
      color: Hue.sand.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(18),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (value, label)) in stats.indexed) ...[
            if (i > 0) VerticalDivider(width: 1, thickness: 1, color: Hue.line),
            Expanded(
              child: MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Never cut off: a long one gets smaller.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(value, style: Hue.display(21)),
                      ),
                      const SizedBox(height: 2),
                      Text(label, style: Hue.body(12, color: Hue.muted)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Nothing here yet: a picture, what belongs here, and the way to it.
class HueEmpty extends StatelessWidget {
  const HueEmpty({
    super.key,
    required this.title,
    required this.sub,
    required this.art,
    this.action = '',
    this.onAction,
  });
  final String title;
  final String sub;

  /// A key of [StockArt].
  final String art;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: SizedBox(height: 132, child: StockArt(art))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Hue.display(21)),
              const SizedBox(height: 4),
              Text(sub, style: Hue.body(14, color: Hue.muted, height: 1.45)),
              if (onAction != null) ...[
                const SizedBox(height: 16),
                HueButton(action, onPressed: onAction),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// For what cannot be undone: it only happens when the finger stays on it
/// until the button is full. A screen reader's double tap does it at once.
class HueHoldButton extends StatefulWidget {
  const HueHoldButton(this.label, {super.key, required this.onHeld});

  /// Says to hold, such as "Hold to delete".
  final String label;
  final VoidCallback onHeld;

  static const time = Duration(milliseconds: 1100);

  @override
  State<HueHoldButton> createState() => _HueHoldButtonState();
}

class _HueHoldButtonState extends State<HueHoldButton>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(
    vsync: this,
    duration: HueHoldButton.time,
    reverseDuration: HueMotion.soft,
    // The wait is what protects people, so it stays with less motion on.
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(_done);
  Offset? _from;
  bool _held = false;

  void _done(AnimationStatus status) {
    if (status != AnimationStatus.completed || _held) return;
    _held = true;
    HapticFeedback.heavyImpact();
    widget.onHeld();
  }

  void _down(PointerDownEvent e) {
    _from = e.position;
    HapticFeedback.selectionClick();
    _fill.forward();
  }

  void _up() {
    _from = null;
    if (!_held) _fill.reverse();
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: Hue.body(15, weight: FontWeight.w700, color: Hue.link),
    );
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: () {
        if (_held) return;
        _held = true;
        widget.onHeld();
      },
      child: Listener(
        onPointerDown: _down,
        onPointerMove: (e) {
          final from = _from;
          if (from != null && (e.position - from).distance > kTouchSlop * 2) {
            _up();
          }
        },
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: LayoutBuilder(
          builder: (_, room) => AnimatedBuilder(
            animation: _fill,
            builder: (_, _) => Container(
              width: room.maxWidth,
              constraints: const BoxConstraints(minHeight: 50),
              clipBehavior: Clip.antiAlias,
              decoration: ShapeDecoration(
                color: Hue.brandSoft,
                shape: StadiumBorder(),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _fill.value,
                      child: const ColoredBox(color: Hue.brand),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    // White where the red has come, red where it has not.
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (r) {
                        // The words start after the padding; the fill does not.
                        final whole = room.maxWidth;
                        final at =
                            ((_fill.value * whole - (whole - r.width) / 2) /
                                    r.width)
                                .clamp(0.0, 1.0);
                        return LinearGradient(
                          colors: [Colors.white, Hue.link],
                          stops: [at, at],
                        ).createShader(r);
                      },
                      child: label,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Words with a number in them: the new one rolls in from the side it counts
/// to, the old one leaves at once.
class HueRoll extends StatefulWidget {
  const HueRoll(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  State<HueRoll> createState() => _HueRollState();
}

class _HueRollState extends State<HueRoll> {
  bool _up = true;

  static int? _number(String text) =>
      int.tryParse(RegExp(r'\d+').firstMatch(text)?[0] ?? '');

  @override
  void didUpdateWidget(HueRoll old) {
    super.didUpdateWidget(old);
    final (was, now) = (_number(old.text), _number(widget.text));
    if (was != null && now != null && was != now) _up = now > was;
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      duration: HueMotion.of(context, HueMotion.soft),
      switchInCurve: HueMotion.curve,
      layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: animation.drive(
            Tween(begin: Offset(0, _up ? 0.7 : -0.7), end: Offset.zero),
          ),
          child: child,
        ),
      ),
      child: Text(
        widget.text,
        key: ValueKey(widget.text),
        textAlign: TextAlign.center,
        style: widget.style,
      ),
    ),
  );
}

/// A ticket: two parts with a notch on each side where it would be torn.
class HueTicket extends StatelessWidget {
  const HueTicket({
    super.key,
    required this.top,
    required this.stub,
    this.onTap,
  });
  final Widget top;
  final Widget stub;

  /// Taps on the upper part. The stub has its own buttons.
  final VoidCallback? onTap;

  static const _corner = 20.0;
  static const _notch = 9.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _part(
        upper: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: top,
          ),
        ),
      ),
      _part(
        upper: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
          child: stub,
        ),
      ),
    ],
  );

  Widget _part({required bool upper, required Widget child}) => CustomPaint(
    foregroundPainter: _TicketLine(upper: upper),
    child: ClipPath(
      clipper: _TicketClip(upper: upper),
      child: Material(color: Hue.white, child: child),
    ),
  );

  /// The outline without the edge where the two parts meet.
  static Path _outline(Size s, bool upper) {
    const c = Radius.circular(_corner);
    const n = Radius.circular(_notch);
    final (w, h) = (s.width, s.height);
    if (upper) {
      return Path()
        ..moveTo(_notch, h)
        ..arcToPoint(Offset(0, h - _notch), radius: n, clockwise: false)
        ..lineTo(0, _corner)
        ..arcToPoint(const Offset(_corner, 0), radius: c)
        ..lineTo(w - _corner, 0)
        ..arcToPoint(Offset(w, _corner), radius: c)
        ..lineTo(w, h - _notch)
        ..arcToPoint(Offset(w - _notch, h), radius: n, clockwise: false);
    }
    return Path()
      ..moveTo(w - _notch, 0)
      ..arcToPoint(Offset(w, _notch), radius: n, clockwise: false)
      ..lineTo(w, h - _corner)
      ..arcToPoint(Offset(w - _corner, h), radius: c)
      ..lineTo(_corner, h)
      ..arcToPoint(Offset(0, h - _corner), radius: c)
      ..lineTo(0, _notch)
      ..arcToPoint(const Offset(_notch, 0), radius: n, clockwise: false);
  }
}

class _TicketClip extends CustomClipper<Path> {
  const _TicketClip({required this.upper});
  final bool upper;

  @override
  Path getClip(Size size) => HueTicket._outline(size, upper)..close();

  @override
  bool shouldReclip(_TicketClip old) => old.upper != upper;
}

class _TicketLine extends CustomPainter {
  _TicketLine({required this.upper});
  final Color color = Hue.line;
  final bool upper;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = color;
    canvas.drawPath(HueTicket._outline(size, upper), line);
    if (upper) return;
    // Where it is torn.
    for (var x = HueTicket._notch + 6; x < size.width - 18; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(x + 4, 0), line);
    }
  }

  @override
  bool shouldRepaint(_TicketLine old) =>
      old.upper != upper || old.color != color;
}
