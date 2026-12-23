import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../hue/hue_motion.dart';
import '../maps_repository.dart';
import 'map_style.dart';
import 'map_support.dart';

/// As on the website: red goes by road, blue is a train, boat, walk or flight.
const _byRoad = Color(0xFFC8321F);
const _otherWay = Color(0xFF2B7FB8);
const _ink = Color(0xFF12232A);
const _picked = Color(0xFFE12E2F);

class RouteMapPoint {
  const RouteMapPoint({
    required this.id,
    required this.lat,
    required this.lng,
    required this.label,
    this.type = 'activity',
    this.number,
    this.area = false,
    this.byRoad = true,
    this.named = false,
    this.dot,
  });

  final String id;
  final double lat;
  final double lng;
  final String label;
  final String type;

  /// The number on the pin. Without one, pins count up in visit order.
  final int? number;

  /// A town or island rather than one spot: framed wider, and marked with
  /// Google's own pin when it has no [number].
  final bool area;

  /// Whether a road leads here from the point before.
  final bool byRoad;

  /// Its name is written under the pin.
  final bool named;

  /// A small dot of this colour in place of a numbered pin.
  final Color? dot;

  LatLng get latLng => LatLng(lat, lng);

  bool get hasCoords => lat.abs() > 0.0001 || lng.abs() > 0.0001;
}

/// Map of the coordinates stored on each place. When [connected], a line joins
/// them in visit order: along the road, or a gentle bend for any other way.
class RouteMap extends ConsumerStatefulWidget {
  const RouteMap({
    super.key,
    required this.points,
    required this.onSelect,
    this.connected = true,
    this.padding = EdgeInsets.zero,
    this.fitMargin = 48,
    this.areaZoom = 11,
    this.active = '',
    this.live = false,
    this.you = false,
  });

  final List<RouteMapPoint> points;
  final ValueChanged<String> onSelect;
  final bool connected;

  /// Edges covered by other controls, so the Google logo and the pins stay clear.
  final EdgeInsets padding;

  /// Space left around the stops when the map frames them. Small maps need less.
  final double fitMargin;

  /// Zoom when the map shows a single [RouteMapPoint.area].
  final double areaZoom;

  /// The picked point: its pin turns red and the map goes there.
  final String active;

  /// The map takes every drag and pinch on it, also inside a page that scrolls.
  final bool live;

  /// Shows where the phone is. Only after they said yes to it.
  final bool you;

  @override
  ConsumerState<RouteMap> createState() => _RouteMapState();
}

/// Where a pin's name goes. [none]: there is no room for it.
enum NameSide { below, right, left, above, none }

const _disc = 32.0;

/// The name beside, over or under a disc around [at].
Rect _nameBox(Offset at, Size name, NameSide side, double disc) {
  final away = disc / 2 + 2;
  final middle = switch (side) {
    NameSide.right => at + Offset(away + name.width / 2, 0),
    NameSide.left => at - Offset(away + name.width / 2, 0),
    NameSide.above => at - Offset(0, away + name.height / 2),
    _ => at + Offset(0, away + name.height / 2),
  };
  return Rect.fromCenter(
    center: middle,
    width: name.width,
    height: name.height,
  );
}

/// A side for every name so that none covers a pin or another name. [pins] are
/// where the pins stand on a map of [size].
List<NameSide> nameSides(List<Offset> pins, List<String> names, Size size) {
  final taken = [
    for (final p in pins) Rect.fromCircle(center: p, radius: _disc / 2 - 2),
  ];
  final map = Offset.zero & size;
  final sides = <NameSide>[];
  for (final (i, name) in names.indexed) {
    // Close enough to the drawn width, which is only known later.
    final box = Size(math.min(name.length * 7.0, 110) + 18, 24);
    final side = NameSide.values.where((s) => s != NameSide.none).where((s) {
      final at = _nameBox(pins[i], box, s, _disc);
      return at.left >= 0 &&
          at.right <= map.right &&
          at.top >= 0 &&
          at.bottom <= map.bottom &&
          !taken.any(at.overlaps);
    }).firstOrNull;
    sides.add(side ?? NameSide.none);
    if (side != null) taken.add(_nameBox(pins[i], box, side, _disc));
  }
  return sides;
}

typedef _Line = ({List<LatLng> path, bool road});
typedef _Pin = ({int number, String name, NameSide side, bool on, Color? dot});

class _RouteMapState extends ConsumerState<RouteMap> {
  GoogleMapController? _controller;
  List<_Line> _lines = const [];

  /// Drawn once for every map in the app.
  static final _pins = <_Pin, (BitmapDescriptor, Offset)>{};

  /// Pictures on their way. One after the other: drawn at once, one now and
  /// then comes out empty.
  static final _drawing = <_Pin, Future<void>>{};
  static Future<void> _queue = Future.value();
  List<NameSide> _sides = const [];
  var _routeToken = 0;

  /// The first look is there at once; after that the camera glides.
  var _framed = false;

  List<RouteMapPoint> get _valid =>
      widget.points.where((p) => p.hasCoords).toList(growable: false);

  @override
  void initState() {
    super.initState();
    _loadLines();
  }

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoints(oldWidget.points, widget.points) ||
        oldWidget.connected != widget.connected) {
      _loadLines();
      _fit();
    } else if (oldWidget.active != widget.active ||
        oldWidget.padding != widget.padding) {
      final to = _valid.where((p) => p.id == widget.active).firstOrNull;
      if (to != null) {
        _show(to.latLng);
      } else if (oldWidget.padding != widget.padding) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      }
    }
  }

  @override
  void dispose() {
    _routeToken++;
    super.dispose();
  }

  bool _samePoints(List<RouteMapPoint> a, List<RouteMapPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].lat != b[i].lat ||
          a[i].lng != b[i].lng ||
          a[i].number != b[i].number ||
          a[i].byRoad != b[i].byRoad ||
          a[i].dot != b[i].dot ||
          a[i].area != b[i].area) {
        return false;
      }
    }
    return true;
  }

  Future<void> _loadLines() async {
    final token = ++_routeToken;
    final points = _withoutDuplicateStops(_valid);
    if (!widget.connected || points.length < 2) {
      _lines = const [];
      return;
    }
    // Neighbours joined by road are asked in one go.
    final parts = <_Line>[];
    for (var i = 1; i < points.length; i++) {
      final (from, to) = (points[i - 1].latLng, points[i].latLng);
      if (!points[i].byRoad) {
        parts.add((path: _bend(from, to), road: false));
      } else if (parts.lastOrNull?.road ?? false) {
        parts.last.path.add(to);
      } else {
        parts.add((path: [from, to], road: true));
      }
    }
    _lines = [
      for (final p in parts)
        if (!p.road) p,
    ];
    final maps = ref.read(mapsRepositoryProvider);
    final roads = await Future.wait([
      for (final p in parts)
        p.road ? maps.roadLine(p.path) : Future.value(p.path),
    ]);
    if (!mounted || token != _routeToken) return;
    setState(() {
      _lines = [
        for (final (i, p) in parts.indexed)
          // Two points back means there is no road between them.
          if (!p.road || roads[i].length > 2)
            (path: roads[i], road: p.road)
          else
            for (var j = 1; j < p.path.length; j++)
              (path: _bend(p.path[j - 1], p.path[j]), road: false),
      ];
    });
    _fit();
  }

  /// Numbered pins, each drawn once. A pin goes on the map when its picture is
  /// ready: swapping several pictures on a map that is already up can leave a
  /// pin with its neighbour's number.
  Future<void> _loadPins() async {
    if (!mapsSupported) return;
    final points = _valid;
    final missing = {for (var i = 0; i < points.length; i++) ?_pinOf(points, i)}
        .difference(_pins.keys.toSet());
    if (missing.isEmpty) return;
    for (final pin in missing) {
      _drawing[pin] ??= _queue = _queue.then((_) async {
        try {
          _pins[pin] = await _drawPin(pin);
        } catch (_) {
          _pins[pin] = (BitmapDescriptor.defaultMarker, const Offset(0.5, 1));
        } finally {
          _drawing.remove(pin);
        }
      });
    }
    await Future.wait([for (final pin in missing) ?_drawing[pin]]);
    if (mounted) setState(() {});
  }

  /// Null: Google's own pin, for a place without a number.
  _Pin? _pinOf(List<RouteMapPoint> points, int i) {
    final p = points[i];
    if (p.dot case final dot?) {
      return (
        number: 0,
        name: '',
        side: NameSide.none,
        on: p.id == widget.active,
        dot: dot,
      );
    }
    final number = p.number ?? (p.area ? null : i + 1);
    return number == null
        ? null
        : (
            number: number,
            name: p.named && _sides[i] != NameSide.none ? p.label : '',
            side: p.named ? _sides[i] : NameSide.none,
            on: p.id == widget.active,
            dot: null,
          );
  }

  Future<void> _move(CameraUpdate to) async {
    try {
      _framed && !HueMotion.still(context)
          ? await _controller?.animateCamera(to)
          : await _controller?.moveCamera(to);
    } catch (_) {
      // The map is not laid out yet; it stays on its starting position.
    }
  }

  /// Goes to one point, near enough to tell it from its neighbours.
  Future<void> _show(LatLng at) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    var near = 0.0;
    try {
      near = await _controller?.getZoomLevel() ?? 0;
    } catch (_) {
      // Not laid out yet.
    }
    await _move(
      widget.live && near < 13
          ? CameraUpdate.newLatLngZoom(at, math.min(near + 1.5, 13))
          : CameraUpdate.newLatLng(at),
    );
  }

  Future<void> _fit() async {
    final points = _valid;
    if (_controller == null || points.isEmpty) return;
    final coords = [
      for (final p in points) p.latLng,
      for (final l in _lines) ...l.path,
    ];
    final lats = coords.map((c) => c.latitude);
    final lngs = coords.map((c) => c.longitude);
    final south = lats.reduce(math.min), north = lats.reduce(math.max);
    final west = lngs.reduce(math.min), east = lngs.reduce(math.max);
    // Bounds this tight would zoom in past street level.
    await _move(
      north - south < 0.005 && east - west < 0.005
          ? CameraUpdate.newLatLngZoom(
              LatLng((north + south) / 2, (east + west) / 2),
              points.every((p) => p.area) ? widget.areaZoom : 15,
            )
          : CameraUpdate.newLatLngBounds(
              LatLngBounds(
                southwest: LatLng(south, west),
                northeast: LatLng(north, east),
              ),
              widget.fitMargin,
            ),
    );
    _framed = true;
  }

  @override
  Widget build(BuildContext context) {
    final points = _valid;
    if (points.isEmpty) {
      return const MapMessage('No mapped stops for this view yet.');
    }
    if (!mapsSupported) {
      return const MapMessage('Maps are available on phones and the web.');
    }

    return LayoutBuilder(
      builder: (context, box) {
        final start = _startCamera(points, box.biggest);
        _sides = _sidesFor(points, start, box.biggest);
        _loadPins();
        return GoogleMap(
          style: mapStyle,
          initialCameraPosition: start,
          onMapCreated: (controller) {
            _controller = controller;
            WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
          },
          padding: widget.padding,
          mapToolbarEnabled: false,
          zoomControlsEnabled: false,
          myLocationButtonEnabled: false,
          myLocationEnabled: widget.you,
          gestureRecognizers: {
            if (widget.live)
              Factory<OneSequenceGestureRecognizer>(
                EagerGestureRecognizer.new,
              ),
          },
          polylines: {
            for (final (i, l) in _lines.indexed) ...{
              // White under the colour, so it reads on any street.
              Polyline(
                polylineId: PolylineId('edge$i'),
                points: l.path,
                color: Colors.white,
                width: 8,
              ),
              Polyline(
                polylineId: PolylineId('way$i'),
                points: l.path,
                color: l.road ? _byRoad : _otherWay,
                width: 5,
                zIndex: 1,
              ),
            },
          },
          markers: {
            for (var i = 0; i < points.length; i++)
              if (_pinOf(points, i) case final pin
                  when pin == null || _pins.containsKey(pin))
                Marker(
                  // A new marker for a new picture, see [_loadPins].
                  markerId: MarkerId(
                    '${points[i].id} ${pin?.number} ${pin?.on} ${pin?.side.name} ${pin?.dot?.toARGB32()}',
                  ),
                  position: points[i].latLng,
                  icon: _pins[pin]?.$1 ?? BitmapDescriptor.defaultMarker,
                  anchor: _pins[pin]?.$2 ?? const Offset(0.5, 1),
                  zIndexInt: (pin?.on ?? false) ? 1000 : points.length - i,
                  consumeTapEvents: true,
                  onTap: () => widget.onSelect(points[i].id),
                  infoWindow: InfoWindow.noText,
                ),
          },
        );
      },
    );
  }

  static double _mercator(double lat) =>
      math.log(math.tan(math.pi / 4 + lat * math.pi / 360));

  List<NameSide> _sidesFor(
    List<RouteMapPoint> points,
    CameraPosition start,
    Size size,
  ) {
    final world = 256 * math.pow(2, start.zoom);
    final mid = size.center(Offset.zero);
    return nameSides(
      [
        for (final p in points)
          mid +
              Offset(
                (p.lng - start.target.longitude) / 360 * world,
                (_mercator(start.target.latitude) - _mercator(p.lat)) /
                    (2 * math.pi) *
                    world,
              ),
      ],
      [for (final p in points) p.named ? p.label : ''],
      size,
    );
  }

  /// Frames every point from the first frame. [_fit] refines it, but a map
  /// that has no size yet ignores that call.
  CameraPosition _startCamera(List<RouteMapPoint> points, Size size) {
    final lats = [for (final p in points) p.lat],
        lngs = [for (final p in points) p.lng];
    final south = lats.reduce(math.min), north = lats.reduce(math.max);
    final west = lngs.reduce(math.min), east = lngs.reduce(math.max);
    final target = LatLng((south + north) / 2, (west + east) / 2);
    if (north - south < 0.005 && east - west < 0.005) {
      return CameraPosition(
        target: target,
        zoom: points.every((p) => p.area) ? widget.areaZoom : 15,
      );
    }
    const y = _mercator;
    double zoom(double pixels, double part) =>
        part <= 0 ? 15 : math.log(math.max(pixels, 40) / 256 / part) / math.ln2;
    final wide = size.width - widget.padding.horizontal - 2 * widget.fitMargin;
    final high = size.height - widget.padding.vertical - 2 * widget.fitMargin;
    return CameraPosition(
      target: target,
      zoom: math
          .min(
            zoom(wide, (east - west) / 360),
            zoom(high, (y(north) - y(south)) / (2 * math.pi)),
          )
          .clamp(1.0, 15.0),
    );
  }
}

/// A gentle bend for boats, trains, walks and flights, whose real path we do
/// not have.
List<LatLng> _bend(LatLng from, LatLng to) {
  final up = to.latitude - from.latitude, right = to.longitude - from.longitude;
  final mid = LatLng(
    (from.latitude + to.latitude) / 2 + right * 0.18,
    (from.longitude + to.longitude) / 2 - up * 0.18,
  );
  double at(double t, double a, double b, double c) =>
      (1 - t) * (1 - t) * a + 2 * (1 - t) * t * b + t * t * c;
  return [
    for (var i = 0; i <= 24; i++)
      LatLng(
        at(i / 24, from.latitude, mid.latitude, to.latitude),
        at(i / 24, from.longitude, mid.longitude, to.longitude),
      ),
  ];
}

/// A dark disc with the visit number, red when picked, and the name on its
/// side when it has one. At three pixels to the point, with where the disc's
/// middle is in the picture.
Future<(BitmapDescriptor, Offset)> _drawPin(_Pin pin) async {
  const scale = 3.0;
  // Dots keep room around them, so a finger finds them.
  final disc = pin.dot != null
      ? 36.0
      : pin.on
      ? 38.0
      : _disc;
  TextPainter text(String value, double size, Color color) => TextPainter(
    text: TextSpan(
      text: value,
      style: TextStyle(
        fontFamily: GoogleFonts.sora().fontFamily,
        color: color,
        fontWeight: FontWeight.w600,
        fontSize: size,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: 110);
  final name = pin.name.isEmpty ? null : text(pin.name, 11, _ink);
  final circle = Rect.fromCircle(center: Offset.zero, radius: disc / 2);
  final box = name == null
      ? null
      : _nameBox(
          Offset.zero,
          Size(name.width + 18, name.height + 7),
          pin.side,
          disc,
        );
  final all = box == null ? circle : circle.expandToInclude(box);
  final width = all.width, height = all.height;
  final center = -all.topLeft;
  final number = text('${pin.number}', pin.on ? 15 : 13, Colors.white);
  final anchor = Offset(center.dx / width, center.dy / height);

  void paint(Canvas canvas) {
    if (pin.dot case final dot?) {
      if (pin.on) {
        canvas.drawCircle(
          center,
          17,
          Paint()..color = dot.withValues(alpha: 0.25),
        );
      }
      canvas.drawCircle(
        center,
        pin.on ? 12.5 : 9.5,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        center,
        pin.on ? 9.5 : 7,
        Paint()..color = dot,
      );
      return;
    }
    if (name != null) {
      final at = box!.shift(center);
      canvas.drawRRect(
        RRect.fromRectAndRadius(at, const Radius.circular(99)),
        Paint()..color = Colors.white,
      );
      name.paint(canvas, at.center - Offset(name.width / 2, name.height / 2));
    }
    canvas.drawCircle(center, disc / 2 - 1, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      disc / 2 - 3.5,
      Paint()..color = pin.on ? _picked : _ink,
    );
    number.paint(canvas, center - Offset(number.width / 2, number.height / 2));
  }

  for (var again = 0; again < 4; again++) {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(scale));
    final image = await recorder.endRecording().toImage(
      (width * scale).round(),
      (height * scale).round(),
    );
    final colors = await image.toByteData();
    final drawn = pin.dot == null
        ? pinDrawn(colors!, image.width, center * scale, disc * scale / 2)
        : colors!.getUint8(
                ((center.dy * scale).round() * image.width +
                            (center.dx * scale).round()) *
                        4 +
                    3,
              ) >
              200;
    if (!drawn) {
      image.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      continue;
    }
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return (
      BitmapDescriptor.bytes(
        bytes!.buffer.asUint8List(),
        width: width,
        height: height,
      ),
      anchor,
    );
  }
  return (BitmapDescriptor.defaultMarker, const Offset(0.5, 1));
}

/// Whether the picture of a pin has its disc and the white number on it: a
/// drawing sometimes comes back empty, and it is kept for as long as the app
/// runs.
bool pinDrawn(ByteData rgba, int width, Offset center, double radius) {
  int at(double x, double y) => (y.round() * width + x.round()) * 4;
  // Near the foot of the disc, below any number.
  if (rgba.getUint8(at(center.dx, center.dy + radius * 0.7) + 3) < 200) {
    return false;
  }
  final reach = radius * 0.35;
  for (var y = center.dy - reach; y <= center.dy + reach; y++) {
    for (var x = center.dx - reach; x <= center.dx + reach; x++) {
      if (rgba.getUint8(at(x, y) + 1) > 200) return true;
    }
  }
  return false;
}

List<RouteMapPoint> _withoutDuplicateStops(List<RouteMapPoint> points) {
  final kept = <RouteMapPoint>[];
  for (final point in points) {
    final last = kept.isEmpty ? null : kept.last;
    if (last != null &&
        (last.lat - point.lat).abs() < 0.00001 &&
        (last.lng - point.lng).abs() < 0.00001) {
      continue;
    }
    kept.add(point);
  }
  return kept;
}
