import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../hue/hue_kit.dart' show Hue;
import '../hue/hue_motion.dart';

/// Where something is on the earth, in degrees.
typedef Spot = ({double lat, double lng});

/// The outlines of the land (`assets/globe`), as points on a ball of size one.
class GlobeLand {
  const GlobeLand(this.rings);

  /// Every outline as x, y, z, one point after the other.
  final List<Float32List> rings;

  static const asset = 'assets/globe/land.json';
  static GlobeLand? _kept;

  static GlobeLand? get kept => _kept;

  static Future<GlobeLand> load([AssetBundle? bundle]) async =>
      _kept ??= GlobeLand.read(await (bundle ?? rootBundle).loadString(asset));

  factory GlobeLand.read(String json) => GlobeLand([
    for (final ring in jsonDecode(json) as List)
      Float32List.fromList([
        for (var i = 0; i < (ring as List).length; i += 2)
          ...onBall((lng: ring[i] / 100, lat: ring[i + 1] / 100)),
      ]),
  ]);
}

const _rad = math.pi / 180;

List<double> onBall(Spot at) {
  final lat = at.lat * _rad, lng = at.lng * _rad;
  return [
    math.cos(lat) * math.cos(lng),
    math.cos(lat) * math.sin(lng),
    math.sin(lat),
  ];
}

/// The ball seen with [middle] in front. x goes right, y down, and z is above
/// zero for the half that faces us.
class GlobeView {
  GlobeView(Spot middle)
    : _sinLat = math.sin(middle.lat * _rad),
      _cosLat = math.cos(middle.lat * _rad),
      _sinLng = math.sin(middle.lng * _rad),
      _cosLng = math.cos(middle.lng * _rad);
  final double _sinLat, _cosLat, _sinLng, _cosLng;

  (double, double, double) turn(double x, double y, double z) {
    final front = _cosLng * x + _sinLng * y;
    return (
      _cosLng * y - _sinLng * x,
      _sinLat * front - _cosLat * z,
      _sinLat * z + _cosLat * front,
    );
  }

  (double, double, double) of(Spot at) {
    final [x, y, z] = onBall(at);
    return turn(x, y, z);
  }
}

/// The size of the ball, in points, at which a place on it is as large as on a
/// Google map at [zoom]. The globe hands over to the map there.
double globeRadius(double zoom, double lat) =>
    256 * math.pow(2, zoom) / (2 * math.pi) / math.cos(lat * _rad);

/// Points from [a] to [b] the short way around the earth.
List<Spot> greatCircle(Spot a, Spot b, {int steps = 24}) {
  final p = onBall(a), q = onBall(b);
  final dot = (p[0] * q[0] + p[1] * q[1] + p[2] * q[2]).clamp(-1.0, 1.0);
  final angle = math.acos(dot);
  if (angle < 1e-6 || math.pi - angle < 1e-6) return [a, b];
  return [
    for (var i = 0; i <= steps; i++)
      () {
        final s = math.sin(angle * (1 - i / steps)) / math.sin(angle);
        final t = math.sin(angle * i / steps) / math.sin(angle);
        final v = [for (var k = 0; k < 3; k++) p[k] * s + q[k] * t];
        return (
          lat: math.asin(v[2].clamp(-1.0, 1.0)) / _rad,
          lng: math.atan2(v[1], v[0]) / _rad,
        );
      }(),
  ];
}

/// Turns the globe to [target] and comes down to it, then fades to what is
/// below. A tap goes there at once.
class GlobeFlight extends StatefulWidget {
  const GlobeFlight({
    super.key,
    required this.target,
    required this.endRadius,
    required this.onLand,
    required this.onDone,
    this.stops = const [],
    this.padding = EdgeInsets.zero,
    this.fadeIn = false,
    this.hold = false,
    this.land,
  });

  final Spot target;

  /// How large the ball is when the map takes over, see [globeRadius].
  final double endRadius;

  /// The places of the trip in order; a line joins them.
  final List<Spot> stops;

  /// Edges covered by other things: the ball stands in the middle of the rest.
  final EdgeInsets padding;

  /// The globe begins to fade: the map can start to move.
  final VoidCallback onLand;

  /// The globe is gone.
  final VoidCallback onDone;

  /// Something is on screen already, so it does not appear at once.
  final bool fadeIn;

  /// The ball stands still until this is false, such as while it is off screen.
  final bool hold;

  /// Tests hand it over; the app reads it from its files.
  final GlobeLand? land;

  static const length = Duration(milliseconds: 2400);

  /// The part of the flight at which it starts to fade.
  static const landing = 0.84;

  @override
  State<GlobeFlight> createState() => _GlobeFlightState();
}

class _GlobeFlightState extends State<GlobeFlight>
    with SingleTickerProviderStateMixin {
  late GlobeLand? _land = widget.land ?? GlobeLand.kept;
  bool _landed = false;

  late final _at =
      AnimationController(vsync: this, duration: GlobeFlight.length)
        ..addListener(_watch)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) widget.onDone();
        });

  @override
  void initState() {
    super.initState();
    if (!widget.hold) _at.forward();
    if (_land == null) _read();
  }

  @override
  void didUpdateWidget(GlobeFlight old) {
    super.didUpdateWidget(old);
    if (old.hold && !widget.hold) _at.forward();
  }

  Future<void> _read() async {
    try {
      final land = await GlobeLand.load();
      if (mounted) setState(() => _land = land);
    } catch (_) {
      // The ball without land still turns.
    }
  }

  void _watch() {
    if (_landed || _at.value < GlobeFlight.landing) return;
    _landed = true;
    widget.onLand();
  }

  void _skip() {
    if (_at.value < GlobeFlight.landing) _at.forward(from: GlobeFlight.landing);
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = TweenSequence<double>([
      if (widget.fadeIn) ...[
        TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 8),
        TweenSequenceItem(tween: ConstantTween(1), weight: 76),
      ] else
        TweenSequenceItem(tween: ConstantTween(1), weight: 84),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 16,
      ),
    ]);
    return Semantics(
      label: 'Flying to the place. Tap to skip.',
      button: true,
      onTap: _skip,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: FadeTransition(
          opacity: _at.drive(fade),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: GlobePainter(flight: widget, at: _at, land: _land),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class GlobePainter extends CustomPainter {
  GlobePainter({required this.flight, required this.at, required this.land})
    : super(repaint: at);
  final GlobeFlight flight;
  final Animation<double> at;
  final GlobeLand? land;

  // The colours of the map (`map_style.dart`), so one runs into the other.
  // Kept from when it was made, so [shouldRepaint] sees a change of look.
  final bool dark = Hue.dark;
  Color get _sky => Color(dark ? 0xFF16242B : 0xFFE4EDED);
  Color get _air => Color(dark ? 0xFF3A5D69 : 0xFFFFFFFF);
  Color get _deep => Color(dark ? 0xFF0B1920 : 0xFF8FB9B8);
  Color get _shore => Color(dark ? 0xFF5F8590 : 0xFF8FB9B8);
  Color get _farWater => Color(dark ? 0xFF1B3B47 : 0xFFC2DCD9);
  Color get _mapWater => Color(dark ? 0xFF10232C : 0xFFA9CDC9);
  Color get _farLand => Color(dark ? 0xFF3A4F54 : 0xFFE9E2D2);
  Color get _mapLand => Color(dark ? 0xFF1B282E : 0xFFF0EEEA);
  static const _red = Color(0xFFE12E2F);

  /// Where the ball stands in [size], and how large it is at [t].
  static (Offset, double) frame(GlobeFlight f, Size size, double t) {
    final room = f.padding.deflateRect(Offset.zero & size);
    final small = math.min(
      math.max(math.min(room.width, room.height), 60) * 0.42,
      f.endRadius,
    );
    // In steps of size, not in points: that is what looks even.
    final near = Curves.easeInOutSine.transform(((t - 0.3) / 0.7).clamp(0, 1));
    return (
      room.center,
      small * math.pow(f.endRadius / small, near).toDouble(),
    );
  }

  /// What is in front at [t]: a third of a turn away at first.
  static Spot middle(GlobeFlight f, double t) {
    final left = 1 - Curves.easeInOutSine.transform((t / 0.72).clamp(0.0, 1.0));
    return (
      lat: f.target.lat + (12 - f.target.lat) * left,
      lng: f.target.lng - 125 * left,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = at.value;
    final (center, radius) = frame(flight, size, t);
    final view = GlobeView(middle(flight, t));
    final ball = Rect.fromCircle(center: center, radius: radius);
    final close = ((t - 0.45) / 0.35).clamp(0.0, 1.0);
    final water = Color.lerp(_farWater, _mapWater, close)!;

    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = _sky);
    // The air around it.
    final air = Rect.fromCircle(center: center, radius: radius * 1.18);
    canvas.drawCircle(
      center,
      radius * 1.18,
      Paint()
        ..shader = RadialGradient(
          colors: [_air, _air.withValues(alpha: 0)],
          stops: const [0.82, 1],
        ).createShader(air),
    );
    // Lit from the upper left; close by it is as flat as the map.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 1.15,
          colors: [water, Color.lerp(_deep, water, close)!],
          stops: const [0.35, 1],
        ).createShader(ball),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(ball));
    if (land case final land?) {
      final shape = landInFront(land, view, center, radius);
      canvas.drawPath(
        shape,
        Paint()..color = Color.lerp(_farLand, _mapLand, close)!,
      );
      canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = _shore.withValues(alpha: 0.6 * (1 - close)),
      );
    }
    // The side away from the light.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 1.3,
          colors: [
            const Color(0x0012232A),
            Color.fromRGBO(18, 35, 42, 0.30 * (1 - close)),
          ],
          stops: const [0.5, 1],
        ).createShader(ball),
    );
    canvas.restore();

    _way(canvas, view, center, radius, t);
    _mark(canvas, view, center, radius, t);
  }

  /// The land in front. What is behind lies along the edge of the ball.
  static Path landInFront(
    GlobeLand land,
    GlobeView view,
    Offset center,
    double radius,
  ) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final ring in land.rings) {
      final points = <Offset>[];
      var seen = false;
      double? edge, before, first;
      var around = 0.0;
      void turnTo(double to) {
        if (before case final from?) around += _turn(from, to);
        before = to;
        first ??= to;
      }

      void add(double x, double y) =>
          points.add(center + Offset(x, y) * radius);
      for (var i = 0; i < ring.length; i += 3) {
        final (x, y, z) = view.turn(ring[i], ring[i + 1], ring[i + 2]);
        turnTo(math.atan2(y, x));
        if (z >= 0) {
          seen = true;
          edge = null;
          add(x, y);
          continue;
        }
        final to = math.atan2(y, x);
        if (edge case final from?) {
          // Along the edge, not straight across the ball.
          final turn = _turn(from, to);
          final steps = (turn.abs() / 0.12).floor();
          for (var s = 1; s <= steps; s++) {
            final a = from + turn * s / (steps + 1);
            add(math.cos(a), math.sin(a));
          }
        }
        add(math.cos(to), math.sin(to));
        edge = to;
      }
      if (!seen) continue;
      path.addPolygon(points, true);
      turnTo(first!);
      // Land with the point right behind us in it goes around the whole edge,
      // so all but the land would be filled. Once more around turns it back.
      if (around > math.pi) {
        path.addOval(Rect.fromCircle(center: center, radius: radius));
      }
    }
    return path;
  }

  /// From one angle to another, the short way.
  static double _turn(double from, double to) {
    final turn = to - from;
    return turn > math.pi
        ? turn - 2 * math.pi
        : turn < -math.pi
        ? turn + 2 * math.pi
        : turn;
  }

  /// The line from place to place, growing while the ball turns.
  void _way(Canvas canvas, GlobeView view, Offset center, double r, double t) {
    final stops = flight.stops;
    if (stops.length < 2) return;
    final grown = ((t - 0.4) / 0.4).clamp(0.0, 1.0) * (stops.length - 1);
    final path = Path();
    for (var i = 1; i < stops.length && i - 1 < grown; i++) {
      final all = greatCircle(stops[i - 1], stops[i]);
      final count = math.max(
        2,
        (all.length * math.min(1, grown - (i - 1))).round(),
      );
      var down = false;
      for (final p in all.take(count)) {
        final (x, y, z) = view.of(p);
        if (z < 0) {
          down = false;
          continue;
        }
        final at = center + Offset(x, y) * r;
        down ? path.lineTo(at.dx, at.dy) : path.moveTo(at.dx, at.dy);
        down = true;
      }
    }
    Paint line(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = color;
    canvas.drawPath(path, line(Colors.white, 5));
    canvas.drawPath(path, line(_red, 2.5));
  }

  /// A dot on every place, and a ring that spreads from where we land.
  void _mark(Canvas canvas, GlobeView view, Offset center, double r, double t) {
    final shown = ((t - 0.25) / 0.2).clamp(0.0, 1.0);
    if (shown == 0) return;
    void dot(Spot at, double size) {
      final (x, y, z) = view.of(at);
      if (z < 0) return;
      final p = center + Offset(x, y) * r;
      canvas.drawCircle(
        p,
        size + 2,
        Paint()..color = Colors.white.withValues(alpha: shown),
      );
      canvas.drawCircle(
        p,
        size,
        Paint()..color = _red.withValues(alpha: shown),
      );
    }

    final (x, y, z) = view.of(flight.target);
    if (z >= 0 && flight.stops.length < 2) {
      final wave = (t * 2.2) % 1;
      canvas.drawCircle(
        center + Offset(x, y) * r,
        6 + 20 * wave,
        Paint()..color = _red.withValues(alpha: 0.28 * (1 - wave) * shown),
      );
    }
    if (flight.stops.length < 2) return dot(flight.target, 5);
    for (final s in flight.stops) {
      dot(s, 4);
    }
  }

  @override
  bool shouldRepaint(GlobePainter old) =>
      old.land != land || old.flight != flight || old.dark != dark;
}

/// Whether the globe plays now: once for each [id] while the app is open, and
/// never when the phone asks for less motion.
bool globeDue(BuildContext context, String id) =>
    id.isNotEmpty && !HueMotion.still(context) && _seen.add(id);

/// The globe has played for [id].
bool globeSeen(String id) => _seen.contains(id);

final _seen = <String>{};

@visibleForTesting
void forgetGlobes() => _seen.clear();
