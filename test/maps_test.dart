import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:travelhues_mapp/features/studio/commute_estimate.dart';
import 'package:travelhues_mapp/features/trips/place_search.dart';
import 'package:travelhues_mapp/shared/maps_repository.dart';
import 'package:travelhues_mapp/shared/widgets/map_style.dart';

/// Answers each request from [reply] and keeps what was asked.
class _FakeApi implements HttpClientAdapter {
  _FakeApi(this.reply);

  final (int, Object) Function(RequestOptions options) reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    requests.add(options);
    final (status, data) = reply(options);
    return ResponseBody.fromString(jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_FakeApi api) => Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = api;

const _a = LatLng(13.75, 100.5), _b = LatLng(13.74, 100.53), _c = LatLng(13.73, 100.56);

Map<String, Object> _route(List<LatLng> path) => {
      'path': [
        for (final p in path) {'lat': p.latitude, 'lng': p.longitude},
      ],
      'durationSeconds': path.isEmpty ? 0 : 754,
      'distanceM': path.isEmpty ? 0 : 3200,
    };

void main() {
  test('the map style is a list Google can read', () {
    final rules = jsonDecode(mapStyle) as List;
    expect(rules, isNotEmpty);
    expect(rules.every((rule) => (rule as Map)['stylers'] is List), isTrue);
  });

  test('a route is asked once and then remembered', () async {
    final api = _FakeApi((_) => (200, _route([_a, _c, _b])));
    final maps = MapsRepository(_dio(api));
    expect(await maps.roadLine([_a, _b]), [_a, _c, _b]);
    expect(await maps.roadLine([_a, _b]), [_a, _c, _b]);
    expect(api.requests, hasLength(1));
    expect(api.requests.single.path, '/maps/route');
  });

  test('a leg with no road is drawn straight', () async {
    final api = _FakeApi((options) {
      final points = (options.data as Map)['points'] as List;
      final reachable = points.length == 2 && (points.first as Map)['lat'] == _a.latitude;
      return (200, _route(reachable ? [_a, _b] : []));
    });
    expect(await MapsRepository(_dio(api)).roadLine([_a, _b, _c]), [_a, _b, _b, _c]);
  });

  test('a failing API gives no line and is tried again later', () async {
    final api = _FakeApi((_) => (503, {'message': 'Maps are not set up yet'}));
    final maps = MapsRepository(_dio(api));
    expect(await maps.roadLine([_a, _b]), isEmpty);
    expect(await maps.roadLine([_a, _b]), isEmpty);
    expect(api.requests, hasLength(2));
  });

  test('place search goes through the API', () async {
    final api = _FakeApi((options) => options.path == '/maps/places'
        ? (200, [
            {'id': 'abc123', 'name': 'Krabi', 'detail': 'Thailand'},
          ])
        : (200, {'name': 'Krabi', 'country': 'TH', 'lat': 8.1, 'lng': 99.1}));
    final search = PlaceSearch(_dio(api));
    final hits = await search.suggest(' kra ', ['TH', 'IN']);
    expect(hits.single.name, 'Krabi');
    expect(api.requests.single.queryParameters, {'input': 'kra', 'countries': 'TH,IN'});
    final place = await search.details(hits.single.id);
    expect((place.country, place.lat), ('TH', 8.1));
  });

  testWidgets('the estimate button reports rounded minutes', (tester) async {
    (int, int)? got;
    final api = _FakeApi((_) => (200, _route([_a, _b])));
    await tester.pumpWidget(ProviderScope(
      overrides: [mapsRepositoryProvider.overrideWithValue(MapsRepository(_dio(api)))],
      child: MaterialApp(
        home: Scaffold(
          body: CommuteEstimateButton(from: _a, to: _b, mode: 'cab', onEstimate: (m, d) => got = (m, d)),
        ),
      ),
    ));
    await tester.tap(find.text('Estimate from Maps'));
    await tester.pumpAndSettle();
    expect(got, (13, 3200));
    expect((api.requests.single.data as Map)['mode'], 'cab');
  });
}
