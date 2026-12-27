import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';

/// Something to smile at while they wait. Only jokes: nothing here may sound
/// like a real booking. The line under it says what Niya is really doing.
const _anyTrip = [
  'Packing your luggage',
  'Sitting on the suitcase to close it',
  'Looking for the other sock',
  'Checking the passport. Then checking it again',
  'Untangling your charger',
  'Asking the locals where they eat',
  'Leaving room for dessert',
  'Practising your holiday face',
  'Writing your out of office reply',
  'Telling the sun you are coming',
];

const _byAir = [
  'Getting your jet ready',
  'Bargaining for the window seat',
  'Warming up the cabin crew smiles',
];

const _byRoad = [
  'Filling up the tank',
  'Fighting over the road trip playlist',
  'Hiding the snacks from the back seat',
];

const _byRail = [
  'Calling dibs on the window seat',
  'Waiting for the chai to come round',
  'Folding the blanket back the way it was',
];

const _changes = [
  'Unpacking and packing again',
  'Shuffling the days like cards',
  'Bribing the itinerary with snacks',
  'Making room for your good idea',
  'Rubbing out the boring bits',
];

/// The lines for this wait: about how they travel, or about the change.
List<String> playfulLines(Answers a, {bool changing = false}) => [
  if (changing)
    ..._changes
  else ...[
    ...switch (a.getting.mode) {
      'Drive' || 'Taxi' || 'Bus' => _byRoad,
      'Train' => _byRail,
      _ => _byAir,
    },
    ..._anyTrip,
  ],
];

/// The names on the drawn route: home, then each stop, or the countries when
/// they are not sure yet. At most [most], keeping the last one.
List<String> routeNames(Answers a, {int most = 5}) {
  final names = [
    if (a.getting.from.isNotEmpty) a.getting.from else 'Home',
    if (a.areas.isEmpty) ...a.countries else for (final s in a.areas) s.name,
  ];
  return names.length <= most ? names : [...names.take(most - 1), names.last];
}

/// The drawings behind the words, one for each place that has its own.
List<String> writingArt(Answers a) {
  final keys = {
    for (final s in a.areas) ?StockArt.guess('${s.name} ${s.country}'),
    if (a.areas.isEmpty)
      for (final c in a.countries) ?StockArt.guess(c),
  };
  return keys.isEmpty ? [StockArt.forPlace(a.destination)] : [...keys];
}

/// Covers the whole screen while Niya writes or changes a plan: the place, a
/// route that draws itself, and playful lines. It says honestly how long it can
/// take and never shows a made-up percentage.
class WritingPage extends StatefulWidget {
  const WritingPage({super.key, required this.answers, this.change = ''});
  final Answers answers;

  /// What they asked to change; empty for a new plan.
  final String change;

  @override
  State<WritingPage> createState() => _WritingPageState();
}

class _WritingPageState extends State<WritingPage> {
  late final Timer _timer;
  late final _art = writingArt(widget.answers);
  late final _names = routeNames(widget.answers);

  /// In another order every time.
  late final _lines = playfulLines(
    widget.answers,
    changing: widget.change.isNotEmpty,
  )..shuffle();
  int _at = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => setState(() => _at++),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  static const _night = Color(0xFF0F191E);

  @override
  Widget build(BuildContext context) {
    final changing = widget.change.isNotEmpty;
    final steps = [
      changing
          ? 'Reading what you want to change'
          : 'Reading what you want from the trip',
      'Putting the places in order',
      'Choosing things to do each day',
      'Still going. It can take up to a minute',
    ];
    final line = _lines[_at % _lines.length];
    // The drawing stays longer than the words.
    final art = _art[_at ~/ 2 % _art.length];
    final step = steps[_at.clamp(0, steps.length - 1)];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _night,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Wide drawings: over the upper part they show more of the place.
            Align(
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                heightFactor: 0.7,
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: AnimatedSwitcher(
                      duration: HueMotion.of(
                        context,
                        const Duration(milliseconds: 900),
                      ),
                      child: SizedBox.expand(
                        key: ValueKey(art),
                        child: StockArt(art),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // White words stay readable on every drawing.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.2, 0.32, 0.5, 0.7],
                  colors: [
                    Color(0xCC0F191E),
                    Color(0x8C0F191E),
                    Color(0x330F191E),
                    Color(0x4D0F191E),
                    _night,
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HueRoundButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      label: 'Back',
                      dark: true,
                      onTap: () =>
                          context.canPop() ? context.pop() : context.go('/'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      changing
                          ? 'Changing your plan'
                          : 'Planning ${widget.answers.where}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.display(27, color: Colors.white),
                    ),
                    if (changing)
                      Text(
                        widget.change,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(14, color: Colors.white70),
                      ),
                    Expanded(
                      flex: 6,
                      child: ExcludeSemantics(child: _Route(names: _names)),
                    ),
                    Expanded(
                      flex: 5,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        // Only scrolls with very large words on a small phone.
                        child: SingleChildScrollView(
                          reverse: true,
                          child: _words(line, step),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _words(String line, String step) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      HueSwap(
        id: line,
        duration: const Duration(milliseconds: 600),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            line,
            style: Hue.display(24, color: Colors.white, height: 1.25),
          ),
        ),
      ),
      const SizedBox(height: 24),
      Row(
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 18, color: Hue.peach),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: HueSwap(
                id: step,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    step,
                    style: Hue.body(
                      14,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

/// A line that draws itself from home through each stop, with a paper plane at
/// its head. With less motion it is simply all there.
class _Route extends StatefulWidget {
  const _Route({required this.names});
  final List<String> names;

  @override
  State<_Route> createState() => _RouteState();
}

class _RouteState extends State<_Route> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 3500 + 1500 * widget.names.length),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HueMotion.still(context)) {
      _run.stop();
      _run.value = 0.9;
    } else if (!_run.isAnimating) {
      _run.repeat();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _RoutePainter(
        run: _run,
        names: widget.names,
        style: Hue.body(13, weight: FontWeight.w600, color: Colors.white),
        // Names on a drawing cannot grow without end.
        scaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
      ),
    ),
  );
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({
    required this.run,
    required this.names,
    required this.style,
    required this.scaler,
  }) : super(repaint: run);
  final Animation<double> run;
  final List<String> names;
  final TextStyle style;
  final TextScaler scaler;

  // Worked out once for each size, not on every frame.
  Size? _size;
  List<Offset> _stops = const [];
  List<TextPainter> _labels = const [];

  /// Where along the line each stop is, 0 to 1.
  List<double> _marks = const [];
  Path _dots = Path();
  Path _whole = Path();
  late final _plane = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(Icons.send_rounded.codePoint),
      style: TextStyle(
        fontFamily: Icons.send_rounded.fontFamily,
        fontSize: 22,
        color: Colors.white,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  static const _label = 30.0;

  void _measure(Size size) {
    if (_size == size) return;
    _size = size;
    final (w, h) = (size.width, size.height);
    final last = names.length - 1;
    // From the bottom left, side to side, up to the last stop.
    _stops = [
      for (var i = 0; i <= last; i++)
        Offset(
          w * (i.isEven ? 0.16 : 0.8),
          h - _label - 8 - (h - _label - 36) * (last == 0 ? 0 : i / last),
        ),
    ];
    _labels = [
      for (final n in names)
        TextPainter(
          text: TextSpan(text: n, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: w * 0.42),
    ];
    _whole = Path()..moveTo(_stops.first.dx, _stops.first.dy);
    final lengths = <double>[0];
    for (var i = 1; i <= last; i++) {
      final (a, b) = (_stops[i - 1], _stops[i]);
      final way = b.dx - a.dx;
      if (last == 1) {
        // One stop: a wide bend, so there is something to follow.
        _whole.cubicTo(
          a.dx + way * 1.05,
          a.dy - h * 0.08,
          a.dx - way * 0.1,
          b.dy + h * 0.2,
          b.dx,
          b.dy,
        );
      } else {
        final lift = math.min(h * 0.22, 70.0);
        _whole.cubicTo(
          a.dx + way * 0.3,
          a.dy - lift,
          a.dx + way * 0.7,
          b.dy + lift * 0.4,
          b.dx,
          b.dy,
        );
      }
      lengths.add(_whole.computeMetrics().fold(0.0, (s, m) => s + m.length));
    }
    final total = math.max(lengths.last, 1.0);
    _marks = [for (final l in lengths) l / total];
    _dots = Path();
    for (final m in _whole.computeMetrics()) {
      for (var at = 0.0; at < m.length; at += 12) {
        _dots.addPath(m.extractPath(at, math.min(at + 5, m.length)), .zero);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height < 90 || size.width < 90 || names.isEmpty) return;
    _measure(size);
    // Out for most of the time, then a rest, then it fades to start again.
    final t = Curves.easeInOut.transform((run.value / 0.82).clamp(0.0, 1.0));
    final seen = 1 - ((run.value - 0.94) / 0.06).clamp(0.0, 1.0);
    _clouds(canvas, size);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      _dots,
      line
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.5),
    );
    for (final m in _whole.computeMetrics()) {
      canvas.drawPath(
        m.extractPath(0, m.length * t),
        line
          ..strokeWidth = 3.5
          ..color = Hue.peach.withValues(alpha: seen),
      );
    }
    for (final (i, at) in _stops.indexed) {
      _stop(canvas, size, at, _labels[i], t >= _marks[i] - 0.001 ? seen : 0);
    }
    for (final m in _whole.computeMetrics()) {
      final head = m.getTangentForOffset(m.length * t);
      if (head == null) continue;
      canvas.save();
      canvas.translate(head.position.dx, head.position.dy);
      canvas.drawCircle(
        Offset.zero,
        19,
        Paint()..color = Hue.brand.withValues(alpha: seen),
      );
      canvas.rotate(math.atan2(head.vector.dy, head.vector.dx));
      if (seen > 0.5) {
        _plane.paint(canvas, Offset(-_plane.width / 2 + 1, -_plane.height / 2));
      }
      canvas.restore();
    }
  }

  void _stop(Canvas canvas, Size size, Offset at, TextPainter name, double on) {
    canvas.drawCircle(at, 9, Paint()..color = Colors.white);
    canvas.drawCircle(
      at,
      5.5,
      Paint()..color = Color.lerp(Hue.slate, Hue.brand, on)!,
    );
    // On its own dark ground, so it reads on any drawing.
    final box = Rect.fromLTWH(
      (at.dx - name.width / 2 - 10).clamp(
        0.0,
        math.max(0.0, size.width - name.width - 20),
      ),
      at.dy + 14,
      name.width + 20,
      name.height + 8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(99)),
      Paint()..color = const Color(0xD912232A),
    );
    name.paint(canvas, box.topLeft + const Offset(10, 4));
  }

  void _clouds(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.13);
    for (final (y, wide, start) in const [
      (0.12, 92.0, 0.1),
      (0.46, 66.0, 0.55),
      (0.72, 110.0, 0.8),
    ]) {
      // Off one side before it comes back on the other.
      final x =
          ((start + run.value) % 1) * (size.width + wide * 2 + 40) - wide - 20;
      final top = size.height * y;
      canvas.drawPath(
        Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, top, wide, wide * 0.26),
              const Radius.circular(99),
            ),
          )
          ..addOval(
            Rect.fromCircle(
              center: Offset(x + wide * 0.38, top + 2),
              radius: wide * 0.2,
            ),
          )
          ..addOval(
            Rect.fromCircle(
              center: Offset(x + wide * 0.62, top + 4),
              radius: wide * 0.15,
            ),
          ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.run != run || old.names != names || old.scaler != scaler;
}
