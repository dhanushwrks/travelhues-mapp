import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/where.dart';

/// How far north a latitude is drawn, as Google Maps does it.
double _north(double lat) =>
    math.log(math.tan(math.pi / 4 + lat * math.pi / 360)) * 180 / math.pi;

/// The outline of a state, in degrees, north up.
class IndiaShape {
  IndiaShape(this.id, this.name, this._rings, this._card);
  final String id;
  final String name;
  final List<List<Offset>> _rings;

  /// The part that is drawn on its own: scattered islands and towns are too
  /// small to see together.
  final List<List<Offset>> _card;

  late final Rect box = _boxOf(_rings);
  late final Path path = _pathOf(_rings);
  late final Rect _cardBox = _boxOf(_card);
  late final Path _cardPath = _pathOf(_card);

  static Rect _boxOf(List<List<Offset>> rings) {
    final all = rings.expand((r) => r);
    return Rect.fromLTRB(
      all.map((p) => p.dx).reduce(math.min),
      all.map((p) => p.dy).reduce(math.min),
      all.map((p) => p.dx).reduce(math.max),
      all.map((p) => p.dy).reduce(math.max),
    );
  }

  static Path _pathOf(List<List<Offset>> rings) {
    final path = Path();
    for (final r in rings) {
      path.addPolygon(r, true);
    }
    return path;
  }

  /// As large as fits in [size], in the middle.
  Path fit(Size size) {
    final scale = math.min(
      size.width / _cardBox.width,
      size.height / _cardBox.height,
    );
    final at = Offset(
      (size.width - _cardBox.width * scale) / 2 - _cardBox.left * scale,
      (size.height - _cardBox.height * scale) / 2 - _cardBox.top * scale,
    );
    return _cardPath.transform(
      (Matrix4.translationValues(
        at.dx,
        at.dy,
        0,
      )..scaleByDouble(scale, scale, 1, 1)).storage,
    );
  }

  bool holds(Offset at) => box.contains(at) && path.contains(at);
}

class IndiaMap {
  IndiaMap(this.states, this._towns);
  final Map<String, IndiaShape> states;
  final Map<String, Where> _towns;

  late final Rect box = states.values
      .map((s) => s.box)
      .reduce((a, b) => a.expandToInclude(b));

  static Offset spot(double lat, double lng) => Offset(lng, -_north(lat));

  /// The state someone is in. Null: not in India.
  IndiaShape? at(Where where) {
    final spot = IndiaMap.spot(where.lat, where.lng);
    IndiaShape? under(Offset at) =>
        states.values.where((s) => s.holds(at)).firstOrNull;
    // The outlines are rough: on a beach, look a few kilometres around.
    return under(spot) ??
        [
          for (final step in const [0.03, 0.07])
            for (final (x, y) in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
              under(spot + Offset(x * step, y * step)),
        ].nonNulls.firstOrNull;
  }

  /// The town to start from. Empty: none we know within 80 km.
  String townNear(Where where) {
    final near = _towns.entries
        .map((t) => (t.key, where.kmTo(t.value.lat, t.value.lng)))
        .reduce((a, b) => a.$2 <= b.$2 ? a : b);
    return near.$2 <= 80 ? near.$1 : '';
  }

  factory IndiaMap.fromJson(Map<String, dynamic> m) {
    List<Offset> ring(List r) => [
      for (var i = 0; i < r.length; i += 2)
        spot((r[i + 1] as num).toDouble(), (r[i] as num).toDouble()),
    ];
    return IndiaMap(
      {
        for (final MapEntry(key: id, value: s)
            in (m['states'] as Map<String, dynamic>).entries)
          id: () {
            final rings = [for (final r in s['rings'] as List) ring(r as List)];
            final card = s['card'] as List?;
            return IndiaShape(id, s['name'] as String, rings, [
              for (final (i, r) in rings.indexed)
                if (card == null || card.contains(i)) r,
            ]);
          }(),
      },
      {
        for (final MapEntry(key: name, value: at)
            in (m['cities'] as Map<String, dynamic>).entries)
          name: Where((at[0] as num).toDouble(), (at[1] as num).toDouble()),
      },
    );
  }
}

final indiaMapProvider = FutureProvider<IndiaMap>(
  (ref) async => IndiaMap.fromJson(
    jsonDecode(await rootBundle.loadString('assets/india/states.json'))
        as Map<String, dynamic>,
  ),
);

/// The state they are in now, once they shared where they are.
final myStateProvider = Provider<IndiaShape?>((ref) {
  final where = ref.watch(whereProvider);
  return where == null
      ? null
      : ref.watch(indiaMapProvider).asData?.value.at(where);
});

/// The town they are in or near. Empty: not known.
final myTownProvider = Provider<String>((ref) {
  final where = ref.watch(whereProvider);
  return where == null
      ? ''
      : ref.watch(indiaMapProvider).asData?.value.townNear(where) ?? '';
});

/// The outline of a state, filled with [color] or with [child].
class StateShape extends ConsumerWidget {
  const StateShape(
    this.id, {
    super.key,
    this.size,
    this._color,
    this.child,
  });
  final String id;

  /// Null: as large as there is room.
  final double? size;
  final Color? _color;
  Color get color => _color ?? Hue.green;
  final Widget? child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shape = ref.watch(indiaMapProvider).asData?.value.states[id];
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: shape == null
            ? null
            : CustomPaint(
                painter: _Under(shape, child == null ? color : null),
                child: child == null
                    ? null
                    : ClipPath(clipper: _Cut(shape), child: child),
              ),
      ),
    );
  }
}

class _Under extends CustomPainter {
  const _Under(this.shape, this.color);
  final IndiaShape shape;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.fit(size);
    if (color case final c?) {
      canvas.drawPath(path, Paint()..color = c);
      return;
    }
    // Lifts the picture off the card.
    canvas
      ..drawPath(
        path.shift(const Offset(0, 5)),
        Paint()
          ..color = const Color(0x3312232A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 5,
      );
  }

  @override
  bool shouldRepaint(_Under old) => old.shape != shape || old.color != color;
}

class _Cut extends CustomClipper<Path> {
  const _Cut(this.shape);
  final IndiaShape shape;

  @override
  Path getClip(Size size) => shape.fit(size);
  @override
  bool shouldReclip(_Cut old) => old.shape != shape;
}
