import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';

/// Small moving pictures that fit any trip, for the time Niya needs to plan.
enum TravelScene {
  suitcase,
  sock,
  passport,
  plane,
  window,
  hotel,
  cable,
  noodles,
  iceCream,
  holidayFace,
  laptop,
  beach,
  car,
  train,
  days,
}

/// One picture in a round frame. It plays once and stays on its last look; with
/// less motion it is there from the start.
class TravelPicture extends StatefulWidget {
  const TravelPicture(this.scene, {super.key});
  final TravelScene scene;

  @override
  State<TravelPicture> createState() => _TravelPictureState();
}

class _TravelPictureState extends State<TravelPicture>
    with SingleTickerProviderStateMixin {
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HueMotion.still(context)) {
      _play.value = 1;
    } else if (!_play.isCompleted) {
      _play.forward();
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(painter: _ScenePainter(widget.scene, _play)),
    ),
  );
}

/// The dashed ring around the picture with a small plane going round.
class TravelRing extends StatefulWidget {
  const TravelRing({super.key, required this.child});
  final Widget child;

  @override
  State<TravelRing> createState() => _TravelRingState();
}

class _TravelRingState extends State<TravelRing>
    with SingleTickerProviderStateMixin {
  late final _round = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HueMotion.still(context)) {
      _round.stop();
      _round.value = 0.12;
    } else if (!_round.isAnimating) {
      _round.repeat();
    }
  }

  @override
  void dispose() {
    _round.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _RingPainter(_round),
        child: LayoutBuilder(
          builder: (_, box) => Padding(
            padding: EdgeInsets.all(box.maxWidth * 0.1),
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.round) : super(repaint: round);
  final Animation<double> round;
  late final _plane = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(Icons.send_rounded.codePoint),
      style: TextStyle(
        fontFamily: Icons.send_rounded.fontFamily,
        fontSize: 18,
        color: Colors.white,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 60) return;
    final middle = size.center(Offset.zero);
    final far = size.shortestSide / 2 - 16;
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = Colors.white30;
    final box = Rect.fromCircle(center: middle, radius: far);
    const parts = 48;
    for (var i = 0; i < parts; i++) {
      canvas.drawArc(
        box,
        i * 2 * math.pi / parts,
        math.pi / parts,
        false,
        dash,
      );
    }
    final turn = round.value * 2 * math.pi - math.pi / 2;
    // The way it came from.
    canvas.drawArc(
      box,
      turn - 1.1,
      1.1,
      false,
      dash
        ..strokeWidth = 3
        ..color = Hue.peach,
    );
    canvas.save();
    canvas.translate(
      middle.dx + far * math.cos(turn),
      middle.dy + far * math.sin(turn),
    );
    canvas.drawCircle(Offset.zero, 16, Paint()..color = Hue.brand);
    canvas.rotate(turn + math.pi / 2);
    _plane.paint(canvas, Offset(-_plane.width / 2 + 1, -_plane.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.round != round;
}

const _red = Color(0xFFD4292A);
const _redDark = Color(0xFFA81F20);
const _peach = Color(0xFFF7B787);
const _cream = Color(0xFFFFF6EC);
const _blush = Color(0xFFFCE3D2);
const _mint = Color(0xFFCFE8DF);
const _sky = Color(0xFFC6DFE6);
const _green = Color(0xFF1F5A4B);
const _leaf = Color(0xFF4E9A82);
const _navy = Color(0xFF1C3540);
const _gold = Color(0xFFF2B84B);
const _grey = Color(0xFF9DB1B7);

/// Every picture is drawn on a sheet of 240 by 240 and scaled to the frame.
class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.play) : super(repaint: play);
  final TravelScene scene;
  final Animation<double> play;

  late Canvas _c;
  double _t = 0;

  /// How far the part from [a] to [b] of the time is, 0 to 1.
  double _part(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_t - a) / (b - a)).clamp(0.0, 1.0));

  /// Up and down [times] while it plays, at rest at the end.
  double _wave(double times) => math.sin(_t * times * 2 * math.pi);

  Paint _fill(Color color) => Paint()..color = color;
  Paint _pen(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  void _box(
    double l,
    double t,
    double r,
    double b,
    double round,
    Color color,
  ) => _c.drawRRect(
    RRect.fromLTRBR(l, t, r, b, Radius.circular(round)),
    _fill(color),
  );

  void _dot(double x, double y, double r, Color color) =>
      _c.drawCircle(Offset(x, y), r, _fill(color));

  void _line(
    double x1,
    double y1,
    double x2,
    double y2,
    Color color,
    double w,
  ) => _c.drawLine(Offset(x1, y1), Offset(x2, y2), _pen(color, w));

  void _cloud(double x, double y, double size, [Color color = Colors.white]) {
    _box(x, y, x + 44 * size, y + 13 * size, 7 * size, color);
    _dot(x + 17 * size, y + 2 * size, 10 * size, color);
    _dot(x + 29 * size, y + 4 * size, 7 * size, color);
  }

  /// Draws [what] moved, turned and scaled around a point.
  void _at(
    double x,
    double y,
    VoidCallback what, {
    double turn = 0,
    double size = 1,
  }) {
    _c.save();
    _c.translate(x, y);
    _c.rotate(turn);
    _c.scale(size);
    what();
    _c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    _t = play.value;
    canvas.save();
    canvas.scale(size.width / 240, size.height / 240);
    canvas.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, 240, 240)));
    switch (scene) {
      case TravelScene.suitcase:
        _suitcase();
      case TravelScene.sock:
        _sock();
      case TravelScene.passport:
        _passport();
      case TravelScene.plane:
        _plane();
      case TravelScene.window:
        _window();
      case TravelScene.hotel:
        _hotel();
      case TravelScene.cable:
        _cable();
      case TravelScene.noodles:
        _noodles();
      case TravelScene.iceCream:
        _iceCream();
      case TravelScene.holidayFace:
        _holidayFace();
      case TravelScene.laptop:
        _laptop();
      case TravelScene.beach:
        _beach();
      case TravelScene.car:
        _car();
      case TravelScene.train:
        _train();
      case TravelScene.days:
        _days();
    }
    canvas.restore();
  }

  void _ground(Color color) => _c.drawPaint(_fill(color));

  void _shirt(Color color) {
    _c.drawPath(
      Path()
        ..moveTo(-12, -16)
        ..lineTo(-28, -7)
        ..lineTo(-22, 5)
        ..lineTo(-15, 1)
        ..lineTo(-15, 20)
        ..lineTo(15, 20)
        ..lineTo(15, 1)
        ..lineTo(22, 5)
        ..lineTo(28, -7)
        ..lineTo(12, -16)
        ..quadraticBezierTo(0, -6, -12, -16)
        ..close(),
      _fill(color),
    );
  }

  void _glasses(double x, double y, Color color) {
    _box(x - 25, y - 7, x - 3, y + 9, 7, color);
    _box(x + 3, y - 7, x + 25, y + 9, 7, color);
    _line(x - 4, y - 3, x + 4, y - 3, color, 3.5);
  }

  void _suitcase() {
    _ground(_blush);
    _box(0, 186, 240, 240, 0, _peach);
    final shut = _part(0.62, 0.78, Curves.easeInOut);
    // One small jump when it is closed at last.
    final hop = -10 * math.sin(math.pi * _part(0.8, 0.94, Curves.linear));
    _c.save();
    _c.translate(0, hop);
    if (shut < 1) {
      final top = 58 + 56 * shut;
      _box(56, top, 184, 124, 12, _redDark);
      _box(65, math.min(top + 9, 116), 175, 124, 7, _peach);
    }
    void drop(double from, double x, double y, VoidCallback what, double turn) {
      final down = _part(from, from + 0.18, Curves.bounceOut);
      if (_t < from || shut >= 1) return;
      _at(x, y - 130 * (1 - down) + 30 * shut, what, turn: turn * (1 - down));
    }

    drop(0.02, 92, 106, () => _shirt(_leaf), -0.7);
    drop(0.2, 146, 104, () => _shirt(_gold), 0.8);
    drop(0.38, 119, 98, () => _glasses(0, 0, _navy), 1.2);
    if (shut >= 1) {
      _c.drawRRect(
        RRect.fromLTRBR(101, 84, 139, 116, const Radius.circular(9)),
        _pen(_navy, 7),
      );
      _box(56, 104, 184, 134, 13, _red);
    }
    _box(56, 114, 184, 190, 13, _red);
    for (final x in [88.0, 120.0, 152.0]) {
      _line(x, 134, x, 176, _redDark, 4);
    }
    _box(108, 118, 132, 128, 4, _gold);
    _dot(76, 193, 7, _navy);
    _dot(164, 193, 7, _navy);
    _c.restore();
  }

  Path get _sockShape => Path()
    ..moveTo(-16, -44)
    ..lineTo(16, -44)
    ..lineTo(16, 8)
    ..quadraticBezierTo(20, 18, 38, 22)
    ..quadraticBezierTo(50, 28, 44, 42)
    ..quadraticBezierTo(38, 48, 20, 46)
    ..quadraticBezierTo(-16, 44, -16, 16)
    ..close();

  void _sock() {
    _ground(_mint);
    _box(0, 176, 240, 240, 0, const Color(0xFFB4D8CB));
    void sock() {
      _c.drawPath(_sockShape, _fill(_red));
      _box(-19, -48, 19, -32, 5, _cream);
      _line(-15, -14, 15, -14, _peach, 6);
      _line(-15, 2, 14, 2, _peach, 6);
    }

    _at(78, 126, sock);
    final found = _part(0.74, 0.86, Curves.easeOutBack);
    if (found == 0) {
      for (final m in _sockShape.computeMetrics()) {
        for (var at = 0.0; at < m.length; at += 14) {
          _at(
            156,
            126,
            () => _c.drawPath(m.extractPath(at, at + 7), _pen(_leaf, 3)),
          );
        }
      }
    } else {
      _at(156, 126, sock, size: found);
    }
    // Looks left and right, then finds it.
    final x = 150 + 44 * math.sin(_part(0, 0.72, Curves.linear) * 3 * math.pi);
    final y = 118 + 16 * math.sin(_part(0, 0.72, Curves.linear) * 5 * math.pi);
    if (found < 1) {
      _at(x, y, () {
        _line(18, 18, 38, 38, _navy, 9);
        _dot(0, 0, 25, const Color(0x59FFFFFF));
        _c.drawCircle(Offset.zero, 25, _pen(_navy, 6));
      }, size: 1 - found.clamp(0.0, 1.0));
    }
  }

  void _tick(double x, double y, double size) {
    if (size <= 0) return;
    _at(x, y, () {
      _dot(0, 0, 27, Colors.white);
      _dot(0, 0, 23, _leaf);
      _c.drawPath(
        Path()
          ..moveTo(-10, 1)
          ..lineTo(-3, 8)
          ..lineTo(11, -7),
        _pen(Colors.white, 6),
      );
    }, size: size);
  }

  void _passport() {
    _ground(_sky);
    final up = _part(0, 0.22, Curves.easeOutBack);
    _at(120, 124 + 130 * (1 - up), () {
      _at(20, -10, () {
        _box(-44, -64, 44, 50, 7, _cream);
        _line(-28, -48, 28, -48, _peach, 6);
        for (final x in [-26.0, -18.0, -12.0, -2.0, 6.0, 16.0, 24.0]) {
          _line(x, -36, x, -22, _navy, 3);
        }
      }, turn: 0.2);
      _box(-52, -62, 48, 68, 10, _green);
      _box(-52, -62, -42, 68, 5, const Color(0xFF17463A));
      _c.drawCircle(const Offset(3, -12), 24, _pen(_gold, 4));
      _c.drawOval(
        Rect.fromCenter(center: const Offset(3, -12), width: 20, height: 48),
        _pen(_gold, 3),
      );
      _line(-20, -12, 26, -12, _gold, 3);
      _line(-16, 30, 22, 30, _gold, 5);
      _line(-8, 44, 14, 44, _gold, 4);
    }, turn: -0.08);
    // Checked, and then checked again.
    final once =
        _part(0.32, 0.42, Curves.easeOutBack) * (1 - _part(0.54, 0.62));
    final again = _part(0.7, 0.82, Curves.easeOutBack);
    _tick(172, 176, math.max(once, again));
  }

  void _planeBody() {
    // The far wing and the tail go behind.
    _c.drawPath(
      Path()
        ..moveTo(-74, -8)
        ..lineTo(-94, -44)
        ..lineTo(-74, -44)
        ..lineTo(-46, -12)
        ..close(),
      _fill(_red),
    );
    _c.drawPath(
      Path()
        ..moveTo(8, -12)
        ..lineTo(-14, -42)
        ..lineTo(0, -42)
        ..lineTo(36, -12)
        ..close(),
      _fill(_grey),
    );
    _c.drawPath(
      Path()
        ..moveTo(-84, -14)
        ..lineTo(52, -18)
        ..quadraticBezierTo(90, -14, 92, 4)
        ..quadraticBezierTo(88, 18, 52, 18)
        ..lineTo(-36, 18)
        ..quadraticBezierTo(-72, 12, -84, -14)
        ..close(),
      _fill(Colors.white),
    );
    _c.drawPath(
      Path()
        ..moveTo(62, -13)
        ..quadraticBezierTo(80, -10, 84, -2)
        ..lineTo(62, -2)
        ..close(),
      _fill(_navy),
    );
    for (var i = 0; i < 7; i++) {
      _box(-46 + i * 14, -9, -39 + i * 14, 0, 3, _sky);
    }
    _c.drawPath(
      Path()
        ..moveTo(14, 8)
        ..lineTo(-30, 46)
        ..lineTo(-12, 46)
        ..lineTo(44, 8)
        ..close(),
      _fill(_red),
    );
  }

  void _plane() {
    _ground(_sky);
    _dot(178, 62, 24, _gold);
    for (final (x, y, size) in const [
      (30.0, 60.0, 1.0),
      (170.0, 96.0, 0.8),
      (100.0, 188.0, 1.3),
      (250.0, 170.0, 1.0),
    ]) {
      _cloud(x + 70 - 130 * _t, y, size);
    }
    final come = _part(0, 0.3);
    _at(
      120 - 170 * (1 - come),
      124 + 40 * (1 - come) + 5 * _wave(2),
      _planeBody,
      turn: -0.12,
    );
  }

  void _window() {
    _ground(_cream);
    _c.save();
    final glass = RRect.fromLTRBR(72, 46, 168, 194, const Radius.circular(46));
    _c.drawRRect(glass.inflate(17), _fill(const Color(0xFFE7DDD0)));
    _c.drawRRect(glass.inflate(8), _fill(Colors.white));
    _c.clipRRect(glass);
    _ground(const Color(0xFF9FCBD8));
    _dot(142, 80, 17, _gold);
    for (final (x, y, size) in const [
      (60.0, 92.0, 0.9),
      (150.0, 118.0, 0.7),
      (190.0, 82.0, 0.9),
    ]) {
      _cloud(x + 40 - 80 * _t, y, size);
    }
    _c.drawPath(
      Path()
        ..moveTo(60, 200)
        ..lineTo(60, 166)
        ..lineTo(150, 142)
        ..lineTo(156, 128)
        ..lineTo(162, 128)
        ..lineTo(160, 148)
        ..lineTo(110, 200)
        ..close(),
      _fill(Colors.white),
    );
    _line(155, 130, 158, 144, _red, 7);
    // The shade goes up.
    final low = 200 - 146 * _part(0.08, 0.4, Curves.easeInOut);
    _box(66, 30, 174, low, 0, const Color(0xFFF3EBE0));
    _box(104, low - 11, 136, low - 5, 3, _grey);
    _c.restore();
  }

  void _hotel() {
    _ground(_navy);
    for (final (x, y) in const [
      (52.0, 74.0),
      (86.0, 40.0),
      (196.0, 112.0),
      (150.0, 34.0),
    ]) {
      _dot(x, y, 2.2, _cream);
    }
    _dot(182, 66, 19, _cream);
    _dot(174, 60, 17, _navy);
    _box(0, 192, 240, 240, 0, _green);
    _box(70, 72, 170, 196, 8, _peach);
    _box(62, 64, 178, 78, 6, _red);
    // One window after the other lights up.
    for (var i = 0; i < 9; i++) {
      final on = _part(0.1 + 0.07 * ((i * 5) % 9), 0.2 + 0.07 * ((i * 5) % 9));
      final (x, y) = (84.0 + (i % 3) * 28, 88.0 + (i ~/ 3) * 26);
      _box(x, y, x + 16, y + 17, 3, Color.lerp(_navy, _gold, on)!);
    }
    _box(104, 166, 136, 196, 5, _green);
    _dot(129, 182, 2.4, _gold);
    _box(94, 160, 146, 168, 4, _red);
    for (final x in [44.0, 196.0]) {
      _line(x, 180, x, 198, const Color(0xFF6B4A33), 6);
      _dot(x, 164, 19, _leaf);
    }
  }

  void _cable() {
    _ground(_blush);
    final knot = 1 - _part(0.1, 0.8, Curves.easeInOut);
    final path = Path();
    for (var i = 0; i <= 120; i++) {
      final f = i / 120;
      final loops = math.sin(f * math.pi) * knot;
      final x = 52 + 122 * f + 34 * loops * math.sin(f * 22);
      final y =
          122 + 46 * loops * math.cos(f * 26) + 5 * math.sin(f * 2 * math.pi);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    _c.drawPath(path, _pen(_navy, 7));
    _box(24, 104, 58, 140, 8, Colors.white);
    _line(12, 114, 24, 114, _grey, 5);
    _line(12, 130, 24, 130, _grey, 5);
    _box(172, 78, 214, 166, 9, _green);
    _box(177, 86, 209, 154, 4, _mint);
    // The battery fills once the cable is straight.
    final full = _part(0.8, 0.98);
    _box(184, 146 - 50 * full, 202, 148, 3, _leaf);
    _c.drawPath(
      Path()
        ..moveTo(196, 104)
        ..lineTo(187, 122)
        ..lineTo(194, 122)
        ..lineTo(190, 138)
        ..lineTo(201, 118)
        ..lineTo(194, 118)
        ..close(),
      _fill(full > 0.6 ? _gold : _grey),
    );
  }

  void _noodles() {
    _ground(_blush);
    _box(0, 184, 240, 240, 0, _peach);
    for (final (i, x) in const [92.0, 120.0, 148.0].indexed) {
      final path = Path();
      for (var y = 0; y <= 44; y += 2) {
        final sway = 6 * math.sin(y / 8 + _t * 14 + i);
        y == 0 ? path.moveTo(x + sway, 88.0) : path.lineTo(x + sway, 88.0 - y);
      }
      _c.drawPath(path, _pen(Colors.white70, 6));
    }
    _c.drawOval(const Rect.fromLTRB(54, 96, 186, 126), _fill(_gold));
    for (var i = 0; i < 6; i++) {
      _c.drawArc(
        Rect.fromLTWH(62 + i * 17, 98, 30, 18),
        math.pi,
        math.pi,
        false,
        _pen(_cream, 4),
      );
    }
    _dot(86, 108, 10, Colors.white);
    _dot(86, 108, 5, const Color(0xFFF08A3C));
    _dot(148, 110, 6, _leaf);
    _dot(136, 106, 5, _leaf);
    // The chopsticks lift some, twice.
    final lift =
        20 * math.sin(math.pi * 2 * _part(0.1, 0.9, Curves.linear)).abs();
    for (final x in [112.0, 119.0, 126.0]) {
      _line(x, 108, x + 4, 92 - lift, _cream, 4);
    }
    _line(114, 88 - lift, 208, 42 - lift, _navy, 5);
    _line(116, 98 - lift, 212, 60 - lift, _navy, 5);
    _c.drawPath(
      Path()
        ..moveTo(50, 112)
        ..quadraticBezierTo(56, 178, 96, 186)
        ..lineTo(144, 186)
        ..quadraticBezierTo(184, 178, 190, 112)
        ..quadraticBezierTo(120, 142, 50, 112)
        ..close(),
      _fill(_red),
    );
    _c.drawPath(
      Path()
        ..moveTo(62, 144)
        ..quadraticBezierTo(120, 166, 178, 144),
      _pen(_cream, 5),
    );
  }

  void _iceCream() {
    _ground(_mint);
    _c.drawPath(
      Path()
        ..moveTo(86, 128)
        ..lineTo(154, 128)
        ..lineTo(120, 214)
        ..close(),
      _fill(_gold),
    );
    for (final (a, b, c, d) in const [
      (98.0, 130.0, 128.0, 192.0),
      (120.0, 130.0, 138.0, 168.0),
      (142.0, 130.0, 112.0, 192.0),
      (120.0, 130.0, 102.0, 168.0),
    ]) {
      _line(a, b, c, d, const Color(0xFFD9962B), 3);
    }
    for (final (i, (x, y, color)) in const [
      (100.0, 112.0, Color(0xFFF59C9C)),
      (140.0, 112.0, _cream),
      (120.0, 80.0, Color(0xFF8A5A44)),
    ].indexed) {
      final down = _part(0.05 + i * 0.2, 0.25 + i * 0.2, Curves.bounceOut);
      if (_t < 0.05 + i * 0.2) continue;
      _dot(x, y - 120 * (1 - down), 27, color);
    }
    final cherry = _part(0.68, 0.86, Curves.bounceOut);
    if (_t > 0.68) {
      final y = 48 - 80 * (1 - cherry);
      _line(120, y, 128, y - 17, _green, 3.5);
      _dot(120, y, 9, _red);
    }
  }

  void _holidayFace() {
    _ground(_sky);
    for (var i = 0; i < 12; i++) {
      _at(
        120,
        124,
        () => _box(-5, -92, 5, -70, 5, _gold),
        turn: i * math.pi / 6 + _t * 0.6,
      );
    }
    _dot(120, 124, 60, _gold);
    _dot(84, 138, 9, const Color(0xFFF59C6A));
    _dot(156, 138, 9, const Color(0xFFF59C6A));
    // The smile gets better with practice.
    final smile =
        _part(0.05, 0.3) - 0.7 * _part(0.36, 0.44) + 0.7 * _part(0.48, 0.66);
    _c.drawPath(
      Path()
        ..moveTo(96, 146)
        ..quadraticBezierTo(120, 146 + 40 * smile, 144, 146),
      _pen(_navy, 6),
    );
    final on = _part(0.66, 0.84, Curves.bounceOut);
    if (_t < 0.66) {
      _dot(102, 114, 6, _navy);
      _dot(138, 114, 6, _navy);
    } else {
      _at(120, 114 - 100 * (1 - on), () => _glasses(0, 0, _navy), size: 1.45);
    }
  }

  void _laptop() {
    _ground(_peach);
    _box(58, 64, 182, 154, 9, _navy);
    _box(66, 72, 174, 146, 4, Colors.white);
    _dot(154, 88, 9, _gold);
    for (final (i, wide) in const [58.0, 82.0, 70.0, 40.0].indexed) {
      final said = _part(0.04 + i * 0.17, 0.2 + i * 0.17, Curves.linear);
      if (said > 0) {
        _line(
          78,
          88 + i * 13,
          78 + wide * said,
          88 + i * 13,
          i == 0 ? _red : _grey,
          5,
        );
      }
    }
    _c.drawPath(
      Path()
        ..moveTo(44, 154)
        ..lineTo(196, 154)
        ..lineTo(208, 170)
        ..lineTo(32, 170)
        ..close(),
      _fill(_grey),
    );
    // Sent, and off it flies.
    final off = _part(0.74, 0.98, Curves.easeOut);
    if (off > 0) {
      _at(140 + 34 * off, 128 - 70 * off, () {
        _c.drawPath(
          Path()
            ..moveTo(-20, 4)
            ..lineTo(24, -16)
            ..lineTo(8, 20)
            ..lineTo(0, 8)
            ..close(),
          _fill(_red),
        );
        _line(0, 8, 24, -16, _redDark, 2.5);
      });
    }
  }

  void _beach() {
    _ground(_blush);
    final up = _part(0, 0.6, Curves.easeOut);
    _dot(120, 146 - 62 * up, 34, _gold);
    _box(0, 128, 240, 240, 0, const Color(0xFF5FA9B8));
    for (final (i, y) in const [142.0, 158.0].indexed) {
      final path = Path();
      for (var x = -10; x <= 250; x += 5) {
        final wave = y + 3.5 * math.sin(x / 11 + _t * 9 * (i.isEven ? 1 : -1));
        x == -10 ? path.moveTo(-10, wave) : path.lineTo(x.toDouble(), wave);
      }
      _c.drawPath(path, _pen(Colors.white70, 3));
    }
    _c.drawPath(
      Path()
        ..moveTo(0, 190)
        ..quadraticBezierTo(120, 158, 240, 190)
        ..lineTo(240, 240)
        ..lineTo(0, 240)
        ..close(),
      _fill(const Color(0xFFF5D9A8)),
    );
    // A palm that nods in the wind.
    _c.drawPath(
      Path()
        ..moveTo(60, 192)
        ..quadraticBezierTo(62, 130, 82, 92),
      _pen(const Color(0xFF7A5238), 8),
    );
    for (final turn in const [-2.9, -2.2, -1.3, -0.5, 0.2]) {
      _at(82, 92, () {
        _c.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(26, -16, 52, 6)
            ..quadraticBezierTo(24, 4, 0, 0)
            ..close(),
          _fill(_green),
        );
      }, turn: turn + 0.07 * _wave(2));
    }
    _line(166, 200, 158, 140, _cream, 5);
    _at(158, 142, () {
      _c.drawArc(
        const Rect.fromLTRB(-42, -32, 42, 32),
        math.pi,
        math.pi,
        true,
        _fill(_red),
      );
      _c.drawArc(
        const Rect.fromLTRB(-15, -32, 15, 32),
        math.pi,
        math.pi,
        true,
        _fill(_cream),
      );
    }, turn: -0.14);
  }

  void _road(double y) {
    _box(0, y, 240, 240, 0, _navy);
    for (var i = -1; i < 7; i++) {
      final x = i * 48.0 - (_t * 480) % 48;
      _box(x, y + 20, x + 26, y + 25, 2, _cream);
    }
  }

  void _hills(double y) {
    for (var i = 0; i < 4; i++) {
      final x = i * 110.0 - _t * 100;
      _dot(x + 20, y + 40, 66, i.isEven ? _leaf : const Color(0xFF6FB39C));
    }
  }

  void _wheel(double x, double y, double r) {
    _dot(x, y, r, const Color(0xFF0F191E));
    _dot(x, y, r * 0.5, _grey);
    _at(x, y, () => _line(-r * 0.36, 0, r * 0.36, 0, _navy, 3), turn: _t * 26);
  }

  void _car() {
    _ground(_blush);
    _dot(182, 62, 20, _gold);
    _hills(140);
    _road(178);
    _c.save();
    _c.translate(-150 * (1 - _part(0, 0.25)), 1.6 * _wave(9));
    // What did not fit in the boot.
    _box(88, 84, 128, 104, 5, _leaf);
    _box(100, 74, 146, 86, 5, _gold);
    _c.drawPath(
      Path()
        ..moveTo(72, 138)
        ..lineTo(86, 106)
        ..quadraticBezierTo(90, 102, 96, 102)
        ..lineTo(142, 102)
        ..quadraticBezierTo(148, 102, 153, 108)
        ..lineTo(172, 138)
        ..close(),
      _fill(_redDark),
    );
    _box(94, 110, 118, 136, 4, _sky);
    _c.drawPath(
      Path()
        ..moveTo(125, 110)
        ..lineTo(143, 110)
        ..lineTo(158, 136)
        ..lineTo(125, 136)
        ..close(),
      _fill(_sky),
    );
    _box(44, 134, 200, 172, 14, _red);
    _box(188, 142, 201, 152, 4, _gold);
    _wheel(80, 174, 17);
    _wheel(164, 174, 17);
    _c.restore();
  }

  void _train() {
    _ground(_sky);
    _cloud(40 + 60 * (1 - _t), 52, 1);
    _cloud(150 + 60 * (1 - _t), 74, 0.8);
    _hills(140);
    _box(0, 184, 240, 240, 0, const Color(0xFF8A6A50));
    for (var i = -1; i < 9; i++) {
      final x = i * 32.0 - (_t * 480) % 32;
      _box(x, 190, x + 15, 198, 2, const Color(0xFF5E4534));
    }
    _line(0, 186, 240, 186, _grey, 5);
    _c.save();
    _c.translate(-190 * (1 - _part(0, 0.3)), 1.2 * _wave(8));
    _box(-60, 104, 74, 172, 8, _green);
    for (final x in [-10.0, 22.0, 52.0]) {
      _box(x, 118, x + 20, 138, 4, _gold);
    }
    _line(-60, 152, 72, 152, _peach, 5);
    _c.drawPath(
      Path()
        ..moveTo(82, 104)
        ..lineTo(158, 104)
        ..quadraticBezierTo(196, 108, 212, 152)
        ..quadraticBezierTo(214, 172, 200, 172)
        ..lineTo(82, 172)
        ..close(),
      _fill(_red),
    );
    _box(94, 118, 114, 138, 4, _gold);
    _box(122, 118, 142, 138, 4, _gold);
    _c.drawPath(
      Path()
        ..moveTo(154, 116)
        ..quadraticBezierTo(180, 118, 192, 140)
        ..lineTo(154, 140)
        ..close(),
      _fill(_sky),
    );
    _line(84, 154, 206, 154, _cream, 5);
    _line(72, 166, 84, 166, _navy, 5);
    for (final x in [6.0, 46.0, 104.0, 134.0, 182.0]) {
      _wheel(x, 176, 9);
    }
    _c.restore();
  }

  void _days() {
    _ground(_mint);
    // Three days change places, like cards.
    final a = _part(0.12, 0.42, Curves.easeInOut);
    final b = _part(0.52, 0.82, Curves.easeInOut);
    const places = [51.0, 120.0, 189.0];
    double between(int from, int to, double t) =>
        places[from] + (places[to] - places[from]) * t;
    void card(double x, double lift, Color color, int rows, double turn) =>
        _at(x, 126 - lift, () {
          _box(-31, -44, 31, 44, 9, const Color(0x1F12232A));
          _box(-32, -47, 32, 41, 9, Colors.white);
          _c.drawRRect(
            RRect.fromLTRBAndCorners(
              -32,
              -47,
              32,
              -25,
              topLeft: const Radius.circular(9),
              topRight: const Radius.circular(9),
            ),
            _fill(color),
          );
          _dot(-15, -47, 4, _navy);
          _dot(15, -47, 4, _navy);
          for (var i = 0; i < 3; i++) {
            _dot(-19, -10.0 + i * 18, 4.5, i < rows ? color : _sky);
            _line(-8, -10.0 + i * 18, 19, -10.0 + i * 18, _sky, 5);
          }
        }, turn: turn);
    final up = 46 * math.sin(math.pi * a);
    final over = 46 * math.sin(math.pi * b);
    card(between(1, 0, a), -up * 0.5, _leaf, 2, 0);
    card(b == 0 ? places[2] : between(2, 1, b), -over * 0.5, _gold, 1, 0);
    card(
      b == 0 ? between(0, 1, a) : between(1, 2, b),
      up + over,
      _red,
      3,
      0.14 * (math.sin(math.pi * a) + math.sin(math.pi * b)),
    );
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.scene != scene || old.play != play;
}
