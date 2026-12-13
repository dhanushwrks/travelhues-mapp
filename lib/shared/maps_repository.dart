import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../core/api_client.dart';

/// The most stops one route request can carry.
const _maxRoutePoints = 27;

class RouteResult {
  const RouteResult({required this.path, required this.durationSeconds, required this.distanceM});

  /// Empty when Google finds no way between the points.
  final List<LatLng> path;
  final int durationSeconds;
  final int distanceM;
}

/// Google routing through the Travelhues API, which holds the server key.
class MapsRepository {
  MapsRepository(this._dio);

  final Dio _dio;
  final _lines = <String, List<LatLng>>{};

  /// [mode] is a commute mode: walk, cycle, cab, public or self_drive.
  Future<RouteResult> route(List<LatLng> points, {String mode = 'self_drive'}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/maps/route',
      data: {
        'mode': mode,
        'points': [
          for (final p in points) {'lat': p.latitude, 'lng': p.longitude},
        ],
      },
    );
    final data = response.data ?? const {};
    return RouteResult(
      path: [
        for (final p in (data['path'] as List? ?? const []).whereType<Map>())
          LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()),
      ],
      durationSeconds: (data['durationSeconds'] as num?)?.toInt() ?? 0,
      distanceM: (data['distanceM'] as num?)?.toInt() ?? 0,
    );
  }

  /// The line to draw through [stops] in order, by road where there is one.
  /// Empty when routing fails, so the caller can join the stops directly.
  Future<List<LatLng>> roadLine(List<LatLng> stops) async {
    if (stops.length < 2) return const [];
    final key = stops.map((p) => '${p.latitude},${p.longitude}').join(';');
    final cached = _lines[key];
    if (cached != null) return cached;
    try {
      final line = <LatLng>[];
      for (var start = 0; start < stops.length - 1; start += _maxRoutePoints - 1) {
        final end = (start + _maxRoutePoints).clamp(0, stops.length);
        line.addAll(await _section(stops.sublist(start, end)));
      }
      return _lines[key] = line;
    } on DioException {
      return const [];
    }
  }

  /// One request's worth of stops. If no road joins them all (an island hop,
  /// say), each leg is tried alone and the unreachable ones are drawn straight.
  Future<List<LatLng>> _section(List<LatLng> stops) async {
    final whole = (await route(stops)).path;
    if (whole.isNotEmpty) return whole;
    if (stops.length == 2) return stops;
    final line = <LatLng>[];
    for (var i = 0; i < stops.length - 1; i++) {
      final leg = (await route([stops[i], stops[i + 1]])).path;
      line.addAll(leg.isEmpty ? [stops[i], stops[i + 1]] : leg);
    }
    return line;
  }
}

final mapsRepositoryProvider = Provider<MapsRepository>((ref) => MapsRepository(ref.watch(dioProvider)));
