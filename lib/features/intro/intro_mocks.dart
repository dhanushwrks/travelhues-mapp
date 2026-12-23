import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/day_parts.dart' show NumberDisc;

/// Small pictures of the real app for the first-run tour. They are drawn at
/// one width, [demoWidth], and scaled to fit.
const demoWidth = 320.0;

/// Runs a clock from 0 to 1 each time [active] turns on. Without motion it
/// stands at the end.
class _Play extends StatefulWidget {
  const _Play({required this.active, required this.builder});
  final bool active;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<_Play> createState() => _PlayState();
}

class _PlayState extends State<_Play> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _sync();
  }

  @override
  void didUpdateWidget(_Play old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  void _sync() {
    if (HueMotion.still(context)) {
      _clock.value = 1;
    } else if (widget.active) {
      _clock.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: SizedBox(
      width: demoWidth,
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) => widget.builder(context, _clock.value),
      ),
    ),
  );
}

/// How far a part that starts at [from] and takes [span] of the clock is.
double _part(double t, double from, [double span = 0.2]) =>
    HueMotion.curve.transform(((t - from) / span).clamp(0.0, 1.0));

/// Rises into place from [from] on.
Widget _in(double t, double from, Widget child) {
  final p = _part(t, from);
  return Opacity(
    opacity: p,
    child: Transform.translate(offset: Offset(0, 18 * (1 - p)), child: child),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Hue.white,
      borderRadius: BorderRadius.circular(22),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2612232A),
          blurRadius: 24,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: child,
  );
}

Widget _line(Widget leading, String title, String sub, {Widget? trailing}) =>
    Row(
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(14.5, weight: FontWeight.w700),
              ),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(12.5, color: Hue.muted),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );

/// A sentence turns into days.
class PlanDemo extends StatelessWidget {
  const PlanDemo({super.key, required this.active});
  final bool active;

  static const _wish = '6 days in Japan, food and temples';
  static const _days = [
    ('Old Tokyo to neon Tokyo', 'Tokyo'),
    ('Fish market and gardens', 'Tokyo'),
    ('Bullet train to Kyoto', 'Kyoto'),
  ];

  @override
  Widget build(BuildContext context) => _Play(
    active: active,
    builder: (_, t) {
      final typed = (_wish.length * (t / 0.42)).clamp(0, _wish.length).floor();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Card(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_wish.substring(0, typed)}${t < 0.42 ? '|' : ''}',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: Hue.body(14),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: Hue.brand,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _in(
            t,
            0.46,
            _Card(
              child: Column(
                children: [
                  for (final (i, d) in _days.indexed) ...[
                    if (i > 0) const Divider(height: 21, color: Hue.hair),
                    _in(
                      t,
                      0.52 + i * 0.14,
                      _line(NumberDisc('${i + 1}'), d.$1, d.$2),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// A creator who knows the place, and the two ways they help.
class ExpertsDemo extends StatelessWidget {
  const ExpertsDemo({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => _Play(
    active: active,
    builder: (_, t) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _in(
          t,
          0,
          _Card(
            child: _line(
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Hue.clay,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  'M',
                  style: Hue.body(
                    17,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              'Meera',
              'Travel creator, knows Bali',
              trailing: Transform.scale(
                scale: _part(t, 0.14, 0.14),
                child: const Icon(
                  Icons.verified_rounded,
                  color: Hue.green,
                  size: 24,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _in(
          t,
          0.24,
          _Card(
            child: _line(
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: const SizedBox.square(
                  dimension: 52,
                  child: StockArt('lagoon'),
                ),
              ),
              'Bali in 7 days',
              'Use this itinerary',
              trailing: const Icon(
                Icons.add_circle_rounded,
                color: Hue.brand,
                size: 28,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _in(
          t,
          0.46,
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Or build it with Meera',
                  style: Hue.body(14.5, weight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (i, (icon, label)) in const [
                      (Icons.forum_outlined, 'Message'),
                      (Icons.videocam_outlined, 'Video call'),
                      (Icons.route_outlined, 'Made for you'),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _in(
                          t,
                          0.54 + i * 0.12,
                          Container(
                            height: 62,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: Hue.brandSoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(icon, size: 21, color: Hue.link),
                                const SizedBox(height: 4),
                                FittedBox(
                                  child: Text(
                                    label,
                                    style: Hue.body(
                                      12,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// The way through a day draws itself from stop to stop.
class MapDemo extends StatelessWidget {
  const MapDemo({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => _Play(
    active: active,
    builder: (_, t) {
      final way = _part(t, 0.1, 0.6);
      return _Card(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final (i, label) in const [
                  'Overview',
                  'Day 1',
                  'Day 2',
                  'Day 3',
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    flex: i == 0 ? 4 : 3,
                    child: Container(
                      height: 32,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: i == 2 ? Hue.brand : Hue.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: i == 2 ? Hue.brand : Hue.line,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: Hue.body(
                            12.5,
                            weight: FontWeight.w600,
                            color: i == 2 ? Colors.white : Hue.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 148,
                child: CustomPaint(painter: _MapPainter(way)),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _in(
                t,
                0.5,
                _line(
                  const NumberDisc('2'),
                  'Longtail boat to Railay',
                  'To do, 10:00',
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
              child: _in(
                t,
                0.68,
                _line(
                  const NumberDisc('3'),
                  'Ao Nang night market',
                  'To eat, 18:30',
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _MapPainter extends CustomPainter {
  const _MapPainter(this.way);
  final double way;

  static const _stops = [
    Offset(0.14, 0.66),
    Offset(0.5, 0.3),
    Offset(0.84, 0.68),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(Offset o) => Offset(o.dx * size.width, o.dy * size.height);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFBFDDDD),
    );
    final land = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.92)
      ..cubicTo(
        size.width * 0.8,
        size.height * 1.05,
        size.width * 0.7,
        size.height * 0.55,
        size.width * 0.48,
        size.height * 0.72,
      )
      ..cubicTo(
        size.width * 0.3,
        size.height * 0.86,
        size.width * 0.2,
        size.height * 1.05,
        0,
        size.height * 0.92,
      )
      ..close();
    canvas.drawPath(land, Paint()..color = const Color(0xFFF1EFE9));
    canvas.save();
    canvas.clipPath(land);
    final road = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    for (final (a, b) in const [
      (Offset(0, 0.24), Offset(1, 0.1)),
      (Offset(0, 0.62), Offset(1, 0.44)),
      (Offset(0.26, 0), Offset(0.34, 1)),
      (Offset(0.7, 0), Offset(0.62, 1)),
    ]) {
      canvas.drawLine(at(a), at(b), road);
    }
    canvas.restore();

    final (a, b, c) = (at(_stops[0]), at(_stops[1]), at(_stops[2]));
    final ways = [
      (
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(a.dx + 34, a.dy - 8)
          ..lineTo(b.dx - 44, b.dy + 26)
          ..lineTo(b.dx, b.dy),
        const Color(0xFFC8321F),
      ),
      (
        Path()
          ..moveTo(b.dx, b.dy)
          ..quadraticBezierTo(b.dx + 62, b.dy + 2, c.dx, c.dy),
        const Color(0xFF2B7FB8),
      ),
    ];
    for (final (i, (path, color)) in ways.indexed) {
      final part = (way * 2 - i).clamp(0.0, 1.0);
      if (part == 0) continue;
      final line = path.computeMetrics().first;
      final drawn = line.extractPath(0, line.length * part);
      Paint pen(Color c, double w) => Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = w;
      canvas.drawPath(drawn, pen(Colors.white, 8));
      canvas.drawPath(drawn, pen(color, 5));
    }
    for (final (i, o) in [a, b, c].indexed) {
      final there = ((way * 2 - i) * 4 + 1).clamp(0.0, 1.0);
      if (there == 0) continue;
      final last = way * 2 >= i && (i == 2 || way * 2 < i + 1);
      canvas.drawCircle(o, 15 * there, Paint()..color = Colors.white);
      canvas.drawCircle(
        o,
        12.5 * there,
        Paint()..color = last ? Hue.brand : Hue.ink,
      );
      if (there < 1) continue;
      final label = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: Hue.body(12, weight: FontWeight.w700, color: Colors.white),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, o - Offset(label.width / 2, label.height / 2));
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.way != way;
}

/// Bookings from anywhere land on their day.
class BookingsDemo extends StatelessWidget {
  const BookingsDemo({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => _Play(
    active: active,
    builder: (_, t) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (kind, title, sub, code)) in const [
          ('Flight', 'Bengaluru to Bangkok', 'Day 1, 06:40', 'K7P2QX'),
          ('Stay', 'Riverside hotel', 'Day 1, 3 nights', 'HB-2041'),
          ('Activity', 'Floating market tour', 'Day 2, 07:00', 'Ticket'),
        ].indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          _in(
            t,
            0.05 + i * 0.22,
            _Card(
              child: Column(
                children: [
                  _line(
                    KindMark(kind, size: 40),
                    title,
                    sub,
                    trailing: Transform.scale(
                      scale: _part(t, 0.24 + i * 0.22, 0.14),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: Hue.green,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        code == 'Ticket'
                            ? Icons.picture_as_pdf_outlined
                            : Icons.copy_rounded,
                        size: 15,
                        color: Hue.link,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        code == 'Ticket' ? 'Open the ticket' : code,
                        style: Hue.body(
                          13,
                          weight: FontWeight.w700,
                          color: Hue.link,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Who is coming, and what is ready.
class TogetherDemo extends StatelessWidget {
  const TogetherDemo({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => _Play(
    active: active,
    builder: (_, t) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _in(
          t,
          0,
          _Card(
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  height: 40,
                  child: Stack(
                    children: [
                      for (final (i, (letter, color)) in const [
                        ('A', Hue.green),
                        ('R', Hue.clay),
                        ('Y', Hue.ink2),
                      ].indexed)
                        Positioned(
                          left: i * 26,
                          child: Transform.scale(
                            scale: _part(t, 0.1 + i * 0.09, 0.14),
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Hue.white,
                                  width: 2.5,
                                ),
                              ),
                              child: Text(
                                letter,
                                style: Hue.body(
                                  15,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Asha, Riya and you',
                        style: Hue.body(14.5, weight: FontWeight.w700),
                      ),
                      Text(
                        'Everyone can edit',
                        style: Hue.body(12.5, color: Hue.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _in(
          t,
          0.24,
          _Card(
            child: Column(
              children: [
                for (final (i, (title, sub)) in const [
                  ('Visa and arrival card', 'Steps and the official site'),
                  ('Packing list', 'Made for the weather there'),
                  ('Apps to download', 'Taxi, trains and translation'),
                ].indexed) ...[
                  if (i > 0) const Divider(height: 21, color: Hue.hair),
                  _line(
                    HueTick(
                      done: t > 0.48 + i * 0.17,
                      size: 28,
                      color: Hue.green,
                      offColor: Hue.faint,
                    ),
                    title,
                    sub,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
