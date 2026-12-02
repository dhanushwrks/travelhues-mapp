import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';

/// Side length of the canvas every mock is drawn on. The intro scales it to
/// whatever room the screen has.
const mockSize = 320.0;

/// Eased 0..1 progress of [t] between [a] and [b].
double seg(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) =>
    curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

Widget _rise(double v, Widget child, {Offset from = const Offset(0, 22)}) {
  return Opacity(
    opacity: v.clamp(0.0, 1.0),
    child: Transform.translate(
      offset: Offset.lerp(from, Offset.zero, v)!,
      child: child,
    ),
  );
}

/// Plays [builder] once each time the slide becomes active, and rests at the
/// finished frame when the system asks for reduced motion.
class MockStage extends StatefulWidget {
  const MockStage({
    super.key,
    required this.active,
    required this.builder,
    this.duration = const Duration(milliseconds: 2400),
  });

  final bool active;
  final Duration duration;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<MockStage> createState() => _MockStageState();
}

class _MockStageState extends State<MockStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ThMotion.reduced(context)) {
      _controller.value = 1;
    } else if (!_started && widget.active) {
      _started = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant MockStage old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    if (ThMotion.reduced(context)) return;
    if (widget.active) {
      _controller.forward(from: 0);
    } else {
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Decorative art uses fixed type sizes so large system text cannot break it.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: SizedBox(
        width: mockSize,
        height: mockSize,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => widget.builder(context, _controller.value),
        ),
      ),
    );
  }
}

Widget _card({
  required Widget child,
  EdgeInsetsGeometry padding = const EdgeInsets.all(14),
}) {
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      color: ThColors.card,
      borderRadius: BorderRadius.circular(22),
      boxShadow: ThShadows.soft,
    ),
    child: child,
  );
}

const _ink = ThColors.foreground;
const _muted = ThColors.muted;

TextStyle _t(
  double size, {
  FontWeight weight = FontWeight.w600,
  Color color = _ink,
  double? height,
}) =>
    TextStyle(fontSize: size, fontWeight: weight, color: color, height: height);

// ───────────────────────── 1 · plan with experts ─────────────────────────

class ExpertsMock extends StatelessWidget {
  const ExpertsMock({super.key, required this.active, required this.accent});

  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return MockStage(
      active: active,
      builder: (context, t) {
        final press = math.sin(math.pi * seg(t, 0.52, 0.64, Curves.linear));
        final saved = seg(t, 0.58, 0.66, Curves.linear) > 0.5;
        const stops = [
          ('07:00', 'Fushimi Inari at sunrise'),
          ('12:30', 'Lunch at Nishiki Market'),
          ('18:00', 'Evening walk in Gion'),
        ];
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 22,
              right: 22,
              height: 136,
              child: _rise(
                seg(t, 0.0, 0.3),
                from: const Offset(46, 0),
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ThColors.card,
                      boxShadow: ThShadows.soft,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 70,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [accent.withValues(alpha: 0.55), accent],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Stack(
                            children: [
                              const Positioned(
                                left: 14,
                                bottom: 12,
                                child: Icon(
                                  Icons.place_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                              ),
                              Positioned(
                                right: 12,
                                top: 12,
                                child: _chip(
                                  'Itinerary',
                                  Colors.white.withValues(alpha: 0.25),
                                  Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                          child: Text(
                            'Kyoto in 4 days',
                            style: _t(15, weight: FontWeight.w700),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 9,
                                backgroundColor: accent.withValues(alpha: 0.18),
                                child: Text(
                                  'A',
                                  style: _t(
                                    10,
                                    weight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Aanya · Creator',
                                style: _t(
                                  12,
                                  weight: FontWeight.w500,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 146,
              left: 0,
              right: 0,
              child: _rise(
                seg(t, 0.3, 0.46),
                Center(
                  child: Transform.scale(
                    scale: 1 + 0.08 * press,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: saved ? accent : ThColors.primary,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: [
                          BoxShadow(
                            color: ThColors.primary.withValues(alpha: 0.3),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            saved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            saved ? 'Saved' : 'Save itinerary',
                            style: _t(13, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 192,
              left: 22,
              right: 22,
              child: _rise(
                seg(t, 0.56, 0.7),
                from: const Offset(0, 14),
                _card(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Day 1 · Kyoto',
                        style: _t(12, weight: FontWeight.w700, color: accent),
                      ),
                      const SizedBox(height: 6),
                      for (var i = 0; i < stops.length; i++)
                        _rise(
                          seg(t, 0.6 + i * 0.1, 0.76 + i * 0.1),
                          from: const Offset(0, 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 42,
                                  child: Text(
                                    stops[i].$1,
                                    style: _t(11, color: _muted),
                                  ),
                                ),
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    stops[i].$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _t(12.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── 2 · everything in one place ─────────────────────────

class OnePlaceMock extends StatelessWidget {
  const OnePlaceMock({super.key, required this.active, required this.accent});

  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const tiles = [
      (Icons.flight_rounded, 'Flights', 3),
      (Icons.hotel_rounded, 'Stays', 2),
      (Icons.place_rounded, 'Finds', 12),
      (Icons.confirmation_number_rounded, 'Tickets', 5),
    ];
    const scatter = [
      Offset(-70, -50),
      Offset(80, -60),
      Offset(-80, 70),
      Offset(70, 80),
    ];
    const spin = [-0.3, 0.26, 0.22, -0.24];
    const origin = [
      Offset(11, 38),
      Offset(161, 38),
      Offset(11, 176),
      Offset(161, 176),
    ];

    return MockStage(
      active: active,
      builder: (context, t) {
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _rise(
                seg(t, 0, 0.2),
                Center(
                  child: _chip(
                    'Japan · October',
                    accent.withValues(alpha: 0.16),
                    accent,
                    icon: Icons.luggage_rounded,
                  ),
                ),
              ),
            ),
            for (var i = 0; i < tiles.length; i++)
              Positioned(
                left: origin[i].dx,
                top: origin[i].dy,
                width: 148,
                height: 126,
                child: Builder(
                  builder: (context) {
                    final v = seg(
                      t,
                      0.08 + i * 0.1,
                      0.62 + i * 0.08,
                      Curves.easeOutBack,
                    );
                    final fade = seg(t, 0.08 + i * 0.1, 0.3 + i * 0.1);
                    final count = (tiles[i].$3 * seg(t, 0.35 + i * 0.08, 0.85))
                        .round();
                    return Opacity(
                      opacity: fade,
                      child: Transform.translate(
                        offset: Offset.lerp(scatter[i], Offset.zero, v)!,
                        child: Transform.rotate(
                          angle: spin[i] * (1 - v),
                          child: _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.16),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    tiles[i].$1,
                                    size: 19,
                                    color: accent,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '$count',
                                  style: _t(
                                    30,
                                    weight: FontWeight.w800,
                                    height: 1,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tiles[i].$2,
                                  style: _t(
                                    12.5,
                                    weight: FontWeight.w500,
                                    color: _muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── 3 · trip and money together ─────────────────────────

class TogetherMock extends StatelessWidget {
  const TogetherMock({super.key, required this.active, required this.accent});

  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const people = [
      ('Y', Color(0xFFE12E2F)),
      ('R', Color(0xFF2F7D4F)),
      ('M', Color(0xFF5B49B5)),
    ];
    return MockStage(
      active: active,
      builder: (context, t) {
        final total = (6000 * seg(t, 0.2, 0.7)).round();
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 22,
              right: 22,
              height: 118,
              child: _rise(
                seg(t, 0, 0.22),
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 78,
                            height: 34,
                            child: Stack(
                              children: [
                                for (var i = 0; i < people.length; i++)
                                  Positioned(
                                    left: i * 22.0,
                                    child: Transform.scale(
                                      scale: seg(
                                        t,
                                        0.05 + i * 0.08,
                                        0.25 + i * 0.08,
                                        Curves.easeOutBack,
                                      ),
                                      child: Container(
                                        width: 34,
                                        height: 34,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: people[i].$2,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: ThColors.card,
                                            width: 2.5,
                                          ),
                                        ),
                                        child: Text(
                                          people[i].$1,
                                          style: _t(
                                            13,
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
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Goa weekend',
                                  style: _t(14, weight: FontWeight.w700),
                                ),
                                Text(
                                  '3 travellers',
                                  style: _t(
                                    11.5,
                                    weight: FontWeight.w500,
                                    color: _muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        '₹${_grouped(total)}',
                        style: _t(28, weight: FontWeight.w800, height: 1),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'shared so far',
                        style: _t(11.5, weight: FontWeight.w500, color: _muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 128,
              left: 22,
              right: 22,
              child: _rise(
                seg(t, 0.3, 0.46),
                from: const Offset(0, 14),
                _card(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      _rise(
                        seg(t, 0.35, 0.55),
                        from: const Offset(30, 0),
                        _expense('Beach shack dinner', 'Riya paid', '₹2,400'),
                      ),
                      Divider(
                        color: ThColors.border.withValues(alpha: 0.7),
                        height: 1,
                      ),
                      _rise(
                        seg(t, 0.47, 0.67),
                        from: const Offset(30, 0),
                        _expense('Scooter rental', 'You paid', '₹3,600'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 270,
              left: 0,
              right: 0,
              child: _rise(
                seg(t, 0.72, 0.92, Curves.easeOutBack),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.arrow_downward_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'You are owed ₹1,600',
                          style: _t(13.5, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static Widget _expense(String title, String who, String amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _t(13)),
                Text(
                  who,
                  style: _t(11, weight: FontWeight.w500, color: _muted),
                ),
              ],
            ),
          ),
          Text(amount, style: _t(13.5, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ───────────────────────── 4 · trip assistant ─────────────────────────

class AssistantMock extends StatelessWidget {
  const AssistantMock({super.key, required this.active, required this.accent});

  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return MockStage(
      active: active,
      duration: const Duration(milliseconds: 3000),
      builder: (context, t) {
        final typing = seg(t, 0.16, 0.24) * (1 - seg(t, 0.4, 0.46));
        final dots = t * 3000 / 260;
        return Stack(
          children: [
            Positioned(
              top: 6,
              right: 22,
              child: _rise(
                seg(t, 0, 0.16),
                from: const Offset(24, 0),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(5),
                    ),
                  ),
                  child: Text(
                    'Is the fort open on Monday?',
                    style: _t(13, color: Colors.white),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 62,
              left: 22,
              child: Opacity(
                opacity: typing,
                child: _bubble(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: EdgeInsets.only(right: i == 2 ? 0 : 5),
                          child: Opacity(
                            opacity:
                                0.35 +
                                0.65 * ((math.sin(dots - i * 0.9) + 1) / 2),
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: _muted,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 62,
              left: 22,
              right: 50,
              child: _rise(
                seg(t, 0.42, 0.58),
                from: const Offset(-18, 0),
                _bubble(
                  Text(
                    'Yes, 9 to 5. Want it added to Day 2?',
                    style: _t(13, height: 1.35),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 176,
              left: 14,
              right: 14,
              child: Row(
                children: [
                  _rise(
                    seg(t, 0.6, 0.74),
                    from: const Offset(-16, 0),
                    Container(
                      width: 104,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: ThColors.card,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: ThShadows.soft,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.picture_as_pdf_rounded,
                            size: 18,
                            color: ThColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'ticket.pdf',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _t(11.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Opacity(
                      opacity: seg(t, 0.72, 0.8),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: accent,
                        size: 20,
                      ),
                    ),
                  ),
                  _rise(
                    seg(t, 0.78, 0.94, Curves.easeOutBack),
                    from: const Offset(16, 0),
                    Container(
                      width: 140,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ThColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.5),
                          width: 1.4,
                        ),
                        boxShadow: ThShadows.soft,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.flight_rounded,
                                size: 15,
                                color: accent,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  'BLR → GOA',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _t(12.5, weight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: accent,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  'Filed for you',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _t(
                                    11,
                                    weight: FontWeight.w500,
                                    color: _muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static Widget _bubble(Widget child) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(5),
          bottomRight: Radius.circular(18),
        ),
        boxShadow: ThShadows.soft,
      ),
      child: child,
    );
  }
}

// ───────────────────────── 5 · step by step day ─────────────────────────

class StepByStepMock extends StatelessWidget {
  const StepByStepMock({super.key, required this.active, required this.accent});

  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const rows = [
      ('08:30', 'Taxi to the airport', '40 min', 0),
      ('10:15', 'Check-in, Terminal 2', '30 min', 1),
      ('12:40', 'Flight to Goa', '1h 20m', 2),
    ];
    return MockStage(
      active: active,
      builder: (context, t) {
        final pulse = (math.sin(t * math.pi * 8) + 1) / 2;
        return Stack(
          children: [
            Positioned(
              top: 64,
              left: 22,
              right: 22,
              child: _rise(
                seg(t, 0, 0.2),
                _card(
                  padding: const EdgeInsets.fromLTRB(16, 42, 16, 10),
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++)
                        _rise(
                          seg(t, 0.12 + i * 0.1, 0.32 + i * 0.1),
                          from: const Offset(0, 12),
                          Container(
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: rows[i].$4 == 1
                                  ? accent.withValues(alpha: 0.1)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 24,
                                  child: rows[i].$4 == 0
                                      ? Icon(
                                          Icons.check_circle_rounded,
                                          size: 18,
                                          color: accent.withValues(alpha: 0.55),
                                        )
                                      : rows[i].$4 == 1
                                      ? Container(
                                          width: 14 + 3 * pulse,
                                          height: 14 + 3 * pulse,
                                          decoration: BoxDecoration(
                                            color: accent,
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: accent.withValues(
                                                  alpha: 0.35 * pulse,
                                                ),
                                                blurRadius: 8,
                                                spreadRadius: 2,
                                              ),
                                            ],
                                          ),
                                        )
                                      : Icon(
                                          Icons.circle_outlined,
                                          size: 18,
                                          color: _muted.withValues(alpha: 0.6),
                                        ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        rows[i].$1,
                                        style: _t(
                                          11,
                                          weight: FontWeight.w500,
                                          color: _muted,
                                        ),
                                      ),
                                      Text(
                                        rows[i].$2,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: _t(
                                          13.5,
                                          weight: rows[i].$4 == 1
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  rows[i].$3,
                                  style: _t(
                                    11,
                                    weight: FontWeight.w500,
                                    color: _muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 82,
              left: 40,
              child: Opacity(
                opacity: seg(t, 0, 0.2),
                child: Text(
                  'Today · Day 2',
                  style: _t(13, weight: FontWeight.w700, color: accent),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 12,
              right: 12,
              child: Opacity(
                opacity: seg(t, 0.55, 0.68),
                child: Transform.translate(
                  offset: Offset(
                    0,
                    -64 * (1 - seg(t, 0.55, 0.82, Curves.easeOutBack)),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: ThShadows.lifted,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.notifications_active_rounded,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Leave in 15 minutes',
                                style: _t(13.5, weight: FontWeight.w700),
                              ),
                              Text(
                                'Taxi to the airport',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _t(
                                  12,
                                  weight: FontWeight.w500,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── shared bits ─────────────────────────

Widget _chip(String label, Color bg, Color fg, {IconData? icon}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: _t(11.5, weight: FontWeight.w700, color: fg),
        ),
      ],
    ),
  );
}

/// 6000 -> 6,000. Rupee amounts here are small, so plain thousands grouping is enough.
String _grouped(int value) {
  final digits = value.toString();
  if (digits.length <= 3) return digits;
  return '${digits.substring(0, digits.length - 3)},${digits.substring(digits.length - 3)}';
}
