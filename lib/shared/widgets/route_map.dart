import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../hue/hue_kit.dart' show Hue;
import '../hue/hue_motion.dart';
import '../maps_repository.dart';
import 'globe.dart';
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
    this.again = false,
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

  /// Back at a point that has its pin already: only the line goes there.
  final bool again;

  LatLng get latLng => LatLng(lat, lng);

  bool get hasCoords => lat.abs() > 0.0001 || lng.abs() > 0.0001;
}

/// Steers a [RouteMap] from the page around it.
class MapPilot extends ChangeNotifier {
  _RouteMapState? _map;
  RouteMapPoint? _at;

  /// Where the tour is, or null when there is none.
  RouteMapPoint? get at => _at;

  /// Flies from stop to stop, low and at an angle.
  void tour() => _map?._tour();

  /// Ends the tour and stays where it is.
  void stop() => _map?._endTour();

  /// Out to the globe and back.
  void globe() => _map?._globe();

  void _go(RouteMapPoint? to) {
    if (_at == to) return;
    _at = to;
    notifyListeners();
  }
}

/// The part of [path] drawn after [t] of the way, from 0 to 1.
List<LatLng> grownPath(List<LatLng> path, double t) {
  if (t >= 1 || path.length < 2) return path;
  if (t <= 0) return const [];
  double step(LatLng a, LatLng b) {
    final up = b.latitude - a.latitude;
    final right =
        (b.longitude - a.longitude) * math.cos(a.latitude * math.pi / 180);
    return math.sqrt(up * up + right * right);
  }

  var all = 0.0;
  for (var i = 1; i < path.length; i++) {
    all += step(path[i - 1], path[i]);
  }
  var left = all * t;
  final part = [path.first];
  for (var i = 1; i < path.length; i++) {
    final (a, b) = (path[i - 1], path[i]);
    final long = step(a, b);
    if (long < left) {
      left -= long;
      part.add(b);
      continue;
    }
    final k = long == 0 ? 0.0 : left / long;
    part.add(
      LatLng(
        a.latitude + (b.latitude - a.latitude) * k,
        a.longitude + (b.longitude - a.longitude) * k,
      ),
    );
    break;
  }
  return part;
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
    this.globe = '',
    this.pilot,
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

  /// What this map is of, such as a trip. The first time it opens it comes
  /// down from the globe. Empty: it never does.
  final String globe;

  final MapPilot? pilot;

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

class _RouteMapState extends ConsumerState<RouteMap>
    with SingleTickerProviderStateMixin {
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

  /// The globe is over the map, which waits below at [_far].
  bool _flying = false;

  /// It stays a moment longer than [_flying], while it fades.
  bool _overlay = false;
  bool _again = false;
  bool _asked = false;

  /// The globe is there, but the map is further down the page: it starts once
  /// it can be seen.
  bool _waiting = false;
  ScrollPosition? _page;
  static const _far = 4.5;

  /// Lines draw themselves from the first stop to the last. In steps: every
  /// one is sent to Google's map.
  static const _steps = 24;
  var _drawn = _steps;
  late final AnimationController _grow;

  int _tourToken = 0;

  /// Google has had time to draw: before that its map is an empty sheet.
  bool _drawnOnce = false;

  /// How close the camera is, kept only when [mapStyleAt] changes with it.
  double? _zoom;

  void _moved(CameraPosition at) {
    final was = _zoom;
    if (was != null && (was >= townZoom) == (at.zoom >= townZoom)) return;
    setState(() => _zoom = at.zoom);
  }

  /// The look the map was last told, see [paintMaps].
  bool? _dark;

  void _looks() {
    if (_controller == null || _dark == Hue.dark) return;
    _dark = Hue.dark;
    paintMaps(dark: Hue.dark);
  }

  List<RouteMapPoint> get _valid =>
      widget.points.where((p) => p.hasCoords).toList(growable: false);

  @override
  void initState() {
    super.initState();
    _grow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      value: 1,
    )..addListener(_growing);
    widget.pilot?._map = this;
    _loadLines();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    if (!mapsSupported ||
        _valid.isEmpty ||
        widget.globe.isEmpty ||
        globeSeen(widget.globe) ||
        HueMotion.still(context)) {
      return;
    }
    _flying = _overlay = _waiting = true;
    _page = Scrollable.maybeOf(context, axis: Axis.vertical)?.position
      ?..addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  /// Starts the globe when most of the map is on screen.
  void _look() {
    if (!mounted || !_waiting || !_inView()) return;
    _page?.removeListener(_look);
    _page = null;
    setState(() {
      _waiting = false;
      // Another map of the same trip was first.
      if (!globeDue(context, widget.globe)) _overlay = false;
    });
    if (!_overlay) {
      _landed();
      _drawLines();
    }
  }

  bool _inView() {
    final page = Scrollable.maybeOf(context, axis: Axis.vertical);
    final frame = page?.context.findRenderObject();
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    if (frame is! RenderBox || !frame.hasSize) return true;
    final top = box.localToGlobal(Offset.zero, ancestor: frame).dy;
    final seen =
        math.min(top + box.size.height, frame.size.height) - math.max(top, 0);
    return seen >= 0.6 * math.min(box.size.height, frame.size.height);
  }

  void _growing() {
    final now = (Curves.easeInOut.transform(_grow.value) * _steps).round();
    if (now != _drawn) setState(() => _drawn = now);
  }

  void _drawLines() {
    if (_flying || _lines.isEmpty) return;
    HueMotion.still(context) ? _grow.value = 1 : _grow.forward(from: 0);
  }

  void _landed() {
    if (!mounted) return;
    _flying = false;
    _framed = true;
    _fit(const Duration(milliseconds: 1500));
  }

  void _globe() {
    if (_flying || _valid.isEmpty || !mapsSupported) return;
    _endTour();
    if (HueMotion.still(context)) {
      _fit();
      return;
    }
    setState(() {
      _flying = _overlay = _again = true;
      // The lines draw themselves again when it is down.
      if (_lines.isNotEmpty) _drawn = 0;
    });
    // Below the globe, once it covers the map.
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted || !_flying) return;
      final size = context.size;
      if (size == null) return;
      final to = _startCamera(_valid, size);
      _jump(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: to.target, zoom: math.min(_far, to.zoom)),
        ),
      );
    });
  }

  Future<void> _tour() async {
    final stops = _withoutDuplicateStops(_valid);
    if (stops.isEmpty || _flying) return;
    final token = ++_tourToken;
    bool over() => !mounted || token != _tourToken;
    for (final (i, p) in stops.indexed) {
      widget.pilot?._go(p);
      setState(() {});
      if (i > 0 && _apart(stops[i - 1], p) > 0.4) {
        // Far: up first, so there is something to see on the way.
        final (a, b) = (stops[i - 1], p);
        await _move(
          CameraUpdate.newLatLngBounds(
            LatLngBounds(
              southwest: LatLng(math.min(a.lat, b.lat), math.min(a.lng, b.lng)),
              northeast: LatLng(math.max(a.lat, b.lat), math.max(a.lng, b.lng)),
            ),
            widget.fitMargin,
          ),
          const Duration(milliseconds: 1100),
        );
        await Future<void>.delayed(const Duration(milliseconds: 1150));
        if (over()) return;
      }
      CameraUpdate above(double bearing) => CameraUpdate.newCameraPosition(
        CameraPosition(
          target: p.latLng,
          // Low enough for Google's 3D houses, where it has them.
          zoom: p.area ? 12.5 : 17,
          tilt: 55,
          bearing: bearing,
        ),
      );
      final from = i.isEven ? 20.0 : 340.0;
      await _move(above(from), const Duration(milliseconds: 1800));
      await Future<void>.delayed(const Duration(milliseconds: 1750));
      if (over()) return;
      // Slowly round the place. Google also stops drawing when the camera
      // does, which can leave the houses flat.
      await _move(
        above(i.isEven ? 45 : 315),
        const Duration(milliseconds: 2400),
      );
      await Future<void>.delayed(const Duration(milliseconds: 2300));
      if (over()) return;
    }
    _endTour();
    await _fit(const Duration(milliseconds: 1400));
  }

  void _endTour() {
    _tourToken++;
    if (widget.pilot?.at == null) return;
    widget.pilot?._go(null);
    if (mounted) setState(() {});
  }

  /// About how far, in degrees.
  static double _apart(RouteMapPoint a, RouteMapPoint b) =>
      math.max((a.lat - b.lat).abs(), (a.lng - b.lng).abs());

  String get _active => widget.pilot?.at?.id ?? widget.active;

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pilot != widget.pilot) {
      if (oldWidget.pilot?._map == this) oldWidget.pilot?._map = null;
      widget.pilot?._map = this;
    }
    if (!_samePoints(oldWidget.points, widget.points) ||
        oldWidget.connected != widget.connected) {
      _tourToken++;
      if (widget.pilot case final pilot?) {
        // The page is being built: tell it afterwards.
        WidgetsBinding.instance.addPostFrameCallback((_) => pilot._go(null));
      }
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
    _page?.removeListener(_look);
    _routeToken++;
    _tourToken++;
    if (widget.pilot?._map == this) widget.pilot?._map = null;
    _grow.dispose();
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
          a[i].again != b[i].again ||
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
    _drawn = 0;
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
    _drawLines();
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
        on: p.id == _active,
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
            on: p.id == _active,
            dot: null,
          );
  }

  Future<void> _move(CameraUpdate to, [Duration? over]) async {
    if (!_framed || HueMotion.still(context)) return _jump(to);
    try {
      await _controller?.animateCamera(to, duration: over);
    } catch (_) {
      // The map is not laid out yet; it stays on its starting position.
    }
  }

  Future<void> _jump(CameraUpdate to) async {
    try {
      await _controller?.moveCamera(to);
    } catch (_) {
      // As above.
    }
  }

  /// Goes to one point, near enough to tell it from its neighbours.
  Future<void> _show(LatLng at) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _flying) return;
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

  Future<void> _fit([Duration? over]) async {
    final points = _valid;
    if (_controller == null || points.isEmpty || _flying) return;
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
      over,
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
        final fit = _startCamera(points, box.biggest);
        final far = math.min(_far, fit.zoom);
        _sides = _sidesFor(points, fit, box.biggest);
        _loadPins();
        _looks();
        final map = GoogleMap(
          style: mapStyleAt(_zoom ?? (_flying ? far : fit.zoom)),
          onCameraMove: _moved,
          initialCameraPosition: _flying
              ? CameraPosition(target: fit.target, zoom: far)
              : fit,
          onMapCreated: (controller) {
            _controller = controller;
            _looks();
            Future.delayed(const Duration(milliseconds: 450), () {
              if (mounted) setState(() => _drawnOnce = true);
            });
            WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
          },
          padding: widget.padding,
          mapToolbarEnabled: false,
          zoomControlsEnabled: false,
          myLocationButtonEnabled: false,
          myLocationEnabled: widget.you,
          gestureRecognizers: {
            if (widget.live)
              Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
          polylines: {
            for (final (i, l) in _shownLines.indexed) ...{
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
                  when !points[i].again &&
                      (pin == null || _pins.containsKey(pin)))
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
        return Stack(
          fit: StackFit.expand,
          children: [
            Listener(onPointerDown: (_) => _endTour(), child: map),
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _drawnOnce ? 0 : 1,
                duration: HueMotion.soft,
                child: ColoredBox(color: mapGround),
              ),
            ),
            if (_overlay)
              GlobeFlight(
                target: (lat: fit.target.latitude, lng: fit.target.longitude),
                endRadius: globeRadius(far, fit.target.latitude),
                padding: widget.padding,
                fadeIn: _again,
                hold: _waiting,
                stops: [
                  if (widget.connected)
                    for (final p in _withoutDuplicateStops(points))
                      (lat: p.lat, lng: p.lng),
                ],
                onLand: _landed,
                onDone: () {
                  setState(() => _overlay = _flying = false);
                  _drawLines();
                },
              ),
          ],
        );
      },
    );
  }

  /// What is drawn of the lines so far, one after the other.
  List<_Line> get _shownLines {
    if (_drawn >= _steps) return _lines;
    final along = _drawn / _steps * _lines.length;
    return [
      for (final (i, l) in _lines.indexed)
        if (along > i)
          (path: grownPath(l.path, math.min(1, along - i)), road: l.road),
    ];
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
      canvas.drawCircle(center, pin.on ? 9.5 : 7, Paint()..color = dot);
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
