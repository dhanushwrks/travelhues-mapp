import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../maps_repository.dart';
import 'map_support.dart';

const _routeBlue = Color(0xFF4285F4);

class RouteMapPoint {
  const RouteMapPoint({
    required this.id,
    required this.lat,
    required this.lng,
    required this.label,
    this.type = 'activity',
    this.number,
  });

  final String id;
  final double lat;
  final double lng;
  final String label;
  final String type;

  /// The number on the pin. Without one, pins count up in visit order.
  final int? number;

  LatLng get latLng => LatLng(lat, lng);

  bool get hasCoords => lat.abs() > 0.0001 || lng.abs() > 0.0001;
}

/// Map of the coordinates stored on each place. When [connected], the line
/// follows roads between those places, in visit order.
class RouteMap extends ConsumerStatefulWidget {
  const RouteMap({
    super.key,
    required this.points,
    required this.onSelect,
    this.connected = true,
    this.padding = EdgeInsets.zero,
    this.fitMargin = 48,
  });

  final List<RouteMapPoint> points;
  final ValueChanged<String> onSelect;
  final bool connected;

  /// Edges covered by other controls, so the Google logo and the pins stay clear.
  final EdgeInsets padding;

  /// Space left around the stops when the map frames them. Small maps need less.
  final double fitMargin;

  @override
  ConsumerState<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends ConsumerState<RouteMap> {
  GoogleMapController? _controller;
  List<LatLng> _road = const [];
  Map<int, BitmapDescriptor> _pins = const {};
  var _routeToken = 0;
  var _routeSettled = false;

  List<RouteMapPoint> get _valid =>
      widget.points.where((p) => p.hasCoords).toList(growable: false);

  @override
  void initState() {
    super.initState();
    _loadRoad();
    _loadPins();
  }

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoints(oldWidget.points, widget.points) ||
        oldWidget.connected != widget.connected) {
      _loadRoad();
      _loadPins();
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
          a[i].number != b[i].number) {
        return false;
      }
    }
    return true;
  }

  Future<void> _loadRoad() async {
    final token = ++_routeToken;
    final points = _valid;
    if (!widget.connected || points.length < 2) {
      _road = const [];
      _routeSettled = true;
      _fit();
      return;
    }
    _routeSettled = false;
    final road = await ref
        .read(mapsRepositoryProvider)
        .roadLine([for (final p in _withoutDuplicateStops(points)) p.latLng]);
    if (!mounted || token != _routeToken) return;
    setState(() {
      _road = road;
      _routeSettled = true;
    });
    _fit();
  }

  /// Numbered pins, each number drawn once.
  Future<void> _loadPins() async {
    if (!mapsSupported) return;
    final points = _valid;
    final missing = {
      for (var i = 0; i < points.length; i++) points[i].number ?? i + 1,
    }.difference(_pins.keys.toSet());
    if (missing.isEmpty) return;
    final drawn = {for (final n in missing) n: await _numberedPin(n)};
    if (mounted) setState(() => _pins = {..._pins, ...drawn});
  }

  Future<void> _fit() async {
    final controller = _controller;
    final points = _valid;
    if (controller == null || points.isEmpty) return;
    final coords = _road.isNotEmpty ? _road : [for (final p in points) p.latLng];
    final lats = coords.map((c) => c.latitude);
    final lngs = coords.map((c) => c.longitude);
    final south = lats.reduce(math.min), north = lats.reduce(math.max);
    final west = lngs.reduce(math.min), east = lngs.reduce(math.max);
    // Bounds this tight would zoom in past street level.
    final update = north - south < 0.005 && east - west < 0.005
        ? CameraUpdate.newLatLngZoom(LatLng((north + south) / 2, (east + west) / 2), 15)
        : CameraUpdate.newLatLngBounds(
            LatLngBounds(southwest: LatLng(south, west), northeast: LatLng(north, east)),
            widget.fitMargin,
          );
    try {
      await controller.moveCamera(update);
    } catch (_) {
      // The map is not laid out yet; it stays on its starting position.
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = _valid;
    if (points.isEmpty) return const MapMessage('No mapped stops for this view yet.');
    if (!mapsSupported) return const MapMessage('Maps are available on phones and the web.');

    // Follow the road when the router returns one. A straight join is only
    // the last resort, after routing has finished without a path.
    final line = _road.length > 1
        ? _road
        : (widget.connected && _routeSettled
            ? [for (final p in points) p.latLng]
            : const <LatLng>[]);

    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: points.first.latLng,
        zoom: points.length == 1 ? 14 : 12,
      ),
      onMapCreated: (controller) {
        _controller = controller;
        WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      },
      padding: widget.padding,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      myLocationButtonEnabled: false,
      polylines: {
        if (line.length > 1)
          Polyline(
            polylineId: const PolylineId('route'),
            points: line,
            color: _routeBlue.withValues(alpha: 0.9),
            width: 5,
          ),
      },
      markers: {
        for (var i = 0; i < points.length; i++)
          Marker(
            markerId: MarkerId(points[i].id),
            position: points[i].latLng,
            icon: _pins[points[i].number ?? i + 1] ?? BitmapDescriptor.defaultMarker,
            anchor: _pins.containsKey(points[i].number ?? i + 1)
                ? const Offset(0.5, 0.5)
                : const Offset(0.5, 1),
            consumeTapEvents: true,
            onTap: () => widget.onSelect(points[i].id),
          ),
      },
    );
  }
}

/// A white disc with the visit number, at three pixels to the point.
Future<BitmapDescriptor> _numberedPin(int number) async {
  const size = 32.0, scale = 3.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  const center = Offset(size / 2, size / 2);
  canvas.drawCircle(center, size / 2 - 1, Paint()..color = Colors.white);
  canvas.drawCircle(
    center,
    size / 2 - 1,
    Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFBBBBBB),
  );
  final label = TextPainter(
    text: TextSpan(
      text: '$number',
      style: TextStyle(
        fontFamily: GoogleFonts.averageSans().fontFamily,
        color: _routeBlue,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  label.paint(canvas, center - Offset(label.width / 2, label.height / 2));
  final image = await recorder.endRecording().toImage((size * scale).round(), (size * scale).round());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), width: size, height: size);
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
