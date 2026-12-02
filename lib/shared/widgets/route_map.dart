import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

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

/// Map of the coordinates stored on each place. When [connected], the line
/// follows roads between those places, in visit order.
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
  final _controller = MapController();
  List<LatLng> _road = const [];
  var _routeToken = 0;
  var _routeSettled = false;

  List<RouteMapPoint> get _valid =>
      widget.points.where((p) => p.hasCoords).toList(growable: false);

  @override
  void initState() {
    super.initState();
    _loadRoad();
  }

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoints(oldWidget.points, widget.points) ||
        oldWidget.connected != widget.connected) {
      _loadRoad();
    }
  }

  @override
  void dispose() {
    _routeToken++;
    _controller.dispose();
    super.dispose();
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

  Future<void> _loadRoad() async {
    final token = ++_routeToken;
    final points = _valid;
    if (!widget.connected || points.length < 2) {
      if (mounted && token == _routeToken) {
        setState(() {
          _road = const [];
          _routeSettled = true;
        });
      }
      return;
    }
    if (mounted && _routeSettled) setState(() => _routeSettled = false);
    final road = await drivingPath(points);
    if (!mounted || token != _routeToken) return;
    setState(() {
      _road = road;
      _routeSettled = true;
    });
    _fit();
  }

  void _fit() {
    final points = _valid;
    if (points.isEmpty) return;
    final coords = _road.isNotEmpty ? _road : [for (final p in points) p.latLng];
    if (coords.length == 1) {
      _controller.move(coords.first, 14);
      return;
    }
    _controller.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(coords),
        padding: const EdgeInsets.all(48),
        maxZoom: 15,
      ),
    );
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

    // Follow the road when the router returns one. A straight join is only
    // the last resort, after routing has finished without a path.
    final line = _road.length > 1
        ? _road
        : (widget.connected && _routeSettled
            ? [for (final p in points) p.latLng]
            : const <LatLng>[]);

    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: points.first.latLng,
        initialZoom: points.length == 1 ? 14 : 12,
        initialCameraFit: points.length < 2
            ? null
            : CameraFit.bounds(
                bounds: LatLngBounds.fromPoints([for (final p in points) p.latLng]),
                padding: const EdgeInsets.all(48),
                maxZoom: 15,
              ),
        backgroundColor: const Color(0xFFEFECE6),
        onMapReady: _fit,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.travelhues.travelhues_mapp',
        ),
        if (line.length > 1)
          PolylineLayer(
            simplificationTolerance: 0,
            polylines: [
              Polyline(
                points: line,
                color: _routeBlue.withValues(alpha: 0.9),
                strokeWidth: 5,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            for (var i = 0; i < points.length; i++)
              Marker(
                point: points[i].latLng,
                width: 32,
                height: 32,
                child: GestureDetector(
                  onTap: () => widget.onSelect(points[i].id),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFCCCCCC)),
                      boxShadow: const [
                        BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: _routeBlue,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const Align(
          alignment: Alignment.bottomLeft,
          child: ColoredBox(
            color: Color(0xCCFFFFFF),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text('© OpenStreetMap', style: TextStyle(fontSize: 10)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Driving path through the places in visit order. Each leg follows roads.
/// An empty list means the router could not return a path.
Future<List<LatLng>> drivingPath(List<RouteMapPoint> points) async {
  final stops = _withoutDuplicateStops(points);
  if (stops.length < 2) return const [];
  final whole = await _osrm(stops);
  if (whole.length > 2) return whole;
  final stitched = <LatLng>[];
  for (var i = 0; i < stops.length - 1; i++) {
    final leg = await _osrm([stops[i], stops[i + 1]]);
    if (leg.length < 2) continue;
    if (stitched.isEmpty) {
      stitched.addAll(leg);
    } else {
      stitched.addAll(leg.skip(1));
    }
  }
  return stitched;
}

List<RouteMapPoint> _withoutDuplicateStops(List<RouteMapPoint> points) {
  final kept = <RouteMapPoint>[];
  for (final point in points) {
    if (kept.isEmpty) {
      kept.add(point);
      continue;
    }
    final last = kept.last;
    if ((last.lat - point.lat).abs() < 0.00001 &&
        (last.lng - point.lng).abs() < 0.00001) {
      continue;
    }
    kept.add(point);
  }
  return kept;
}

Future<List<LatLng>> _osrm(List<RouteMapPoint> points) async {
  if (points.length < 2) return const [];
  try {
    final coords = points.map((p) => '${p.lng},${p.lat}').join(';');
    final response = await Dio(
      BaseOptions(
        headers: const {
          'User-Agent': 'Travelhues/1.0 (com.travelhues.travelhues_mapp)',
          'Accept': 'application/json',
        },
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 12),
        responseType: ResponseType.json,
      ),
    ).get<dynamic>(
      'https://router.project-osrm.org/route/v1/driving/$coords',
      queryParameters: const {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'false',
      },
    );
    final data = response.data;
    if (data is! Map || data['code'] != 'Ok') return const [];
    final routes = data['routes'];
    if (routes is! List || routes.isEmpty || routes.first is! Map) return const [];
    final geometry = (routes.first as Map)['geometry'];
    if (geometry is! Map) return const [];
    final coordinates = geometry['coordinates'];
    if (coordinates is! List) return const [];
    final line = <LatLng>[];
    for (final pair in coordinates) {
      if (pair is! List || pair.length < 2) continue;
      final lng = pair[0];
      final lat = pair[1];
      if (lng is! num || lat is! num) continue;
      line.add(LatLng(lat.toDouble(), lng.toDouble()));
    }
    return line;
  } catch (_) {
    return const [];
  }
}
