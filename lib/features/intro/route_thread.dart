import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// One dashed route that runs under every slide and doubles as the progress
/// indicator. It scrolls slower than the pages, so it reads as depth.
class RouteThread extends StatelessWidget {
  const RouteThread({
    super.key,
    required this.position,
    required this.count,
    required this.accent,
    this.height = 56,
  });

  /// Fractional page index, e.g. 1.4 while swiping from slide 2 to 3.
  final double position;
  final int count;
  final Color accent;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _ThreadPainter(
          position: position,
          count: count,
          accent: accent,
        ),
      ),
    );
  }
}

class _ThreadPainter extends CustomPainter {
  _ThreadPainter({
    required this.position,
    required this.count,
    required this.accent,
  });

  final double position;
  final int count;
  final Color accent;

  /// Thread speed relative to the pages.
  static const _parallax = 0.55;
  static const _dash = 7.0;
  static const _gap = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final step = w * _parallax;
    final shift = position * step;
    final progressX = shift + w / 2;

    double yAt(double x) =>
        h / 2 + h * 0.27 * math.sin(x / w * math.pi * 1.35 + 0.8);

    final path = Path();
    final startX = -w * 0.6;
    final endX = (count - 1) * step + w * 1.6;
    path.moveTo(startX, yAt(startX));
    for (var x = startX + 6; x <= endX; x += 6) {
      path.lineTo(x, yAt(x));
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(-shift, 0);

    final done = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final ahead = Paint()
      ..color = ThColors.foreground.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    for (final PathMetric metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final segment = metric.extractPath(
          d,
          math.min(d + _dash, metric.length),
        );
        final x = metric.getTangentForOffset(d)?.position.dx ?? 0;
        canvas.drawPath(segment, x <= progressX ? done : ahead);
        d += _dash + _gap;
      }
    }

    // Waypoints: one per slide, the nearest one is the "you are here" pin.
    final current = position.round().clamp(0, count - 1);
    for (var i = 0; i < count; i++) {
      final x = w / 2 + i * step;
      final center = Offset(x, yAt(x));
      final reached = x <= progressX + 0.5;
      if (i == current) {
        canvas.drawCircle(
          center.translate(0, 2),
          11,
          Paint()..color = ThColors.foreground.withValues(alpha: 0.16),
        );
        canvas.drawCircle(center, 11, Paint()..color = Colors.white);
        canvas.drawCircle(center, 5.5, Paint()..color = accent);
      } else {
        canvas.drawCircle(
          center,
          6,
          Paint()..color = reached ? accent : ThColors.card,
        );
        canvas.drawCircle(
          center,
          6,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = reached
                ? accent
                : ThColors.foreground.withValues(alpha: 0.28),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ThreadPainter old) =>
      old.position != position || old.count != count || old.accent != accent;
}
