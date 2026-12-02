import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/env.dart';

const _routeBlue = Color(0xFF4285F4);

class RouteMapPoint {
  const RouteMapPoint({
    required this.id,
    required this.lat,
    required this.lng,
    required this.label,
    this.type = 'activity',
  });

  final String id;
  final double lat;
  final double lng;
  final String label;
  final String type;

  LatLng get latLng => LatLng(lat, lng);

  bool get hasCoords => lat.abs() > 0.0001 || lng.abs() > 0.0001;
}

/// Google map of stored place coordinates. When [connected], the line follows
/// the driving path between those places, the same way the website does.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.points,
    required this.onSelect,
    this.connected = true,
  });

  final List<RouteMapPoint> points;
  final ValueChanged<String> onSelect;
  final bool connected;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  GoogleMapController? _controller;
  List<LatLng> _road = const [];
  var _routeToken = 0;
  final Map<int, BitmapDescriptor> _badges = {};

  List<RouteMapPoint> get _valid =>
      widget.points.where((p) => p.hasCoords).toList(growable: false);

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoints(oldWidget.points, widget.points) ||
        oldWidget.connected != widget.connected) {
      _prepare();
    }
  }

  bool _samePoints(List<RouteMapPoint> a, List<RouteMapPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].lat != b[i].lat || a[i].lng != b[i].lng) {
        return false;
      }
    }
    return true;
  }

  Future<void> _prepare() async {
    final points = _valid;
    await _ensureBadges(points.length);
    await _loadRoad(points);
  }

  Future<void> _ensureBadges(int count) async {
    var changed = false;
    for (var n = 1; n <= count; n++) {
      if (_badges.containsKey(n)) continue;
      _badges[n] = await _numberBadge(n);
      changed = true;
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> _loadRoad(List<RouteMapPoint> points) async {
    final token = ++_routeToken;
    if (!widget.connected || points.length < 2) {
      if (mounted && token == _routeToken) setState(() => _road = const []);
      return;
    }
    final road = await drivingPath(points);
    if (!mounted || token != _routeToken) return;
    setState(() => _road = road);
    await _fit();
  }

  Future<void> _fit() async {
    final controller = _controller;
    final points = _valid;
    if (controller == null || points.isEmpty) return;
    final coords = _road.isNotEmpty ? _road : [for (final p in points) p.latLng];
    try {
      if (coords.length == 1) {
        await controller.animateCamera(CameraUpdate.newLatLngZoom(coords.first, 14));
        return;
      }
      var minLat = coords.first.latitude;
      var maxLat = coords.first.latitude;
      var minLng = coords.first.longitude;
      var maxLng = coords.first.longitude;
      for (final p in coords.skip(1)) {
        minLat = math.min(minLat, p.latitude);
        maxLat = math.max(maxLat, p.latitude);
        minLng = math.min(minLng, p.longitude);
        maxLng = math.max(maxLng, p.longitude);
      }
      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          56,
        ),
      );
    } catch (_) {
      // The map view is not laid out yet. The next update fits it.
    }
  }

  Set<Marker> _markers() {
    final points = _valid;
    return {
      for (var i = 0; i < points.length; i++)
        Marker(
          markerId: MarkerId(points[i].id),
          position: points[i].latLng,
          zIndexInt: 10 + i,
          infoWindow: InfoWindow(title: '${i + 1}. ${points[i].label}'),
          icon: _badges[i + 1] ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          onTap: () => widget.onSelect(points[i].id),
        ),
    };
  }

  Set<Polyline> _polylines() {
    if (!widget.connected) return const {};
    final points = _valid;
    if (points.length < 2) return const {};
    final path = _road.isNotEmpty ? _road : [for (final p in points) p.latLng];
    return {
      Polyline(
        polylineId: const PolylineId('route'),
        color: _routeBlue.withValues(alpha: 0.85),
        width: 5,
        points: path,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final points = _valid;
    if (points.isEmpty) {
      return const ColoredBox(
        color: Color(0xFFEFECE6),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No mapped stops for this view yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF5C6570)),
            ),
          ),
        ),
      );
    }

    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: points.first.latLng,
        zoom: points.length == 1 ? 14 : 12,
      ),
      style: _quietMapStyle,
      markers: _markers(),
      polylines: _polylines(),
      myLocationButtonEnabled: false,
      compassEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      onMapCreated: (controller) {
        _controller = controller;
        _fit();
      },
    );
  }

  @override
  void dispose() {
    _routeToken++;
    _controller = null;
    super.dispose();
  }
}

/// Driving path through the places, in the order they are visited.
/// Falls back to a straight line between the stored coordinates when
/// Google cannot return a road path.
Future<List<LatLng>> drivingPath(List<RouteMapPoint> points) async {
  if (points.length < 2 || AppEnv.googleMapsApiKey.isEmpty) return const [];
  final path = <LatLng>[];
  var start = 0;
  while (start < points.length - 1) {
    final end = math.min(start + 24, points.length - 1);
    final slice = points.sublist(start, end + 1);
    final leg = await _directionsLeg(slice);
    if (leg == null) return const [];
    if (path.isNotEmpty && leg.isNotEmpty) {
      path.addAll(leg.skip(1));
    } else {
      path.addAll(leg);
    }
    if (end == points.length - 1) break;
    start = end;
  }
  return path;
}

Future<List<LatLng>?> _directionsLeg(List<RouteMapPoint> stops) async {
  final middles = stops.length > 2 ? stops.sublist(1, stops.length - 1) : const <RouteMapPoint>[];
  try {
    final response = await Dio().get<Map<String, dynamic>>(
      'https://maps.googleapis.com/maps/api/directions/json',
      queryParameters: {
        'origin': '${stops.first.lat},${stops.first.lng}',
        'destination': '${stops.last.lat},${stops.last.lng}',
        if (middles.isNotEmpty)
          'waypoints': middles.map((p) => '${p.lat},${p.lng}').join('|'),
        'mode': 'driving',
        'key': AppEnv.googleMapsApiKey,
      },
      options: Options(
        receiveTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 12),
      ),
    );
    final data = response.data;
    if (data == null || data['status'] != 'OK') return null;
    final routes = data['routes'];
    if (routes is! List || routes.isEmpty || routes.first is! Map) return null;
    return _roadFromRoute(routes.first as Map);
  } catch (_) {
    return null;
  }
}

List<LatLng> _roadFromRoute(Map route) {
  final path = <LatLng>[];
  final legs = route['legs'];
  if (legs is List) {
    for (final leg in legs) {
      if (leg is! Map) continue;
      final steps = leg['steps'];
      if (steps is! List) continue;
      for (final step in steps) {
        if (step is! Map) continue;
        final polyline = step['polyline'];
        final encoded = polyline is Map ? polyline['points'] : null;
        if (encoded is String && encoded.isNotEmpty) {
          path.addAll(decodePolyline(encoded));
        }
      }
    }
  }
  if (path.isNotEmpty) return path;
  final overview = route['overview_polyline'];
  final encoded = overview is Map ? overview['points'] : null;
  if (encoded is String && encoded.isNotEmpty) return decodePolyline(encoded);
  return const [];
}

/// Google's encoded polyline format.
List<LatLng> decodePolyline(String encoded) {
  final points = <LatLng>[];
  var index = 0;
  var lat = 0;
  var lng = 0;

  int read() {
    var shift = 0;
    var result = 0;
    int byte;
    do {
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20 && index < encoded.length);
    return (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
  }

  while (index < encoded.length) {
    lat += read();
    lng += read();
    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}

Future<BitmapDescriptor> _numberBadge(int number) async {
  const size = 72.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final center = const Offset(size / 2, size / 2);
  canvas.drawCircle(center, 30, Paint()..color = Colors.white);
  canvas.drawCircle(
    center,
    30,
    Paint()
      ..color = const Color(0xFFCCCCCC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3,
  );
  final text = TextPainter(
    text: TextSpan(
      text: '$number',
      style: const TextStyle(
        color: _routeBlue,
        fontSize: 28,
        fontWeight: FontWeight.w600,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  text.paint(canvas, Offset((size - text.width) / 2, (size - text.height) / 2));
  final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return BitmapDescriptor.bytes(
    bytes!.buffer.asUint8List(),
    imagePixelRatio: 2,
  );
}

/// Same quiet style the website applies to its Google map.
const _quietMapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#efece6"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#5c6570"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#efece6"}]},
  {"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","elementType":"geometry","stylers":[{"color":"#e6e2da"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#d7e4d4"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#e3dfd6"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#8b9198"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#f7f4ef"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#c5d5e4"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#6a7f90"}]}
]
''';
