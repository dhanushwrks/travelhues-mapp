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
import 'package:travelhues_mapp/shared/widgets/route_map.dart';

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
  test('an empty picture of a pin is not kept', () {
    const size = 30;
    ByteData picture({required bool disc, required bool number}) {
      final data = ByteData(size * size * 4);
      for (var i = 0; i < size * size; i++) {
        final onNumber = number && i % size == 15 && i ~/ size > 11 && i ~/ size < 19;
        data.setUint8(i * 4 + 1, onNumber ? 255 : 35);
        data.setUint8(i * 4 + 3, disc ? 255 : 0);
      }
      return data;
    }

    bool drawn({required bool disc, required bool number}) => pinDrawn(
          picture(disc: disc, number: number),
          size,
          const Offset(15, 15),
          14,
        );
    expect(drawn(disc: true, number: true), isTrue);
    expect(drawn(disc: false, number: false), isFalse);
    expect(drawn(disc: true, number: false), isFalse);
  });

  test('names of places close together do not cover each other', () {
    const map = Size(360, 220);
    // Tokyo far off; Osaka, Kyoto and Nara side by side.
    final sides = nameSides(
      const [
        Offset(310, 70),
        Offset(45, 140),
        Offset(62, 112),
        Offset(66, 142),
      ],
      const ['Tokyo', 'Osaka', 'Kyoto', 'Nara'],
      map,
    );
    expect(sides, [
      NameSide.below,
      NameSide.below,
      NameSide.right,
      NameSide.right,
    ]);
    // Rather no name than one over another pin.
    expect(
      nameSides(
        const [Offset(20, 20), Offset(20, 50), Offset(50, 20)],
        const ['Osaka', '', ''],
        const Size(70, 70),
      ).first,
      NameSide.none,
    );
  });

  test('the map style is a list Google can read', () {
    final rules = jsonDecode(mapStyle) as List;
    expect(rules, isNotEmpty);
    expect(rules.every((rule) => (rule as Map)['stylers'] is List), isTrue);
  });

  test('towns are hidden from afar and shown close by', () {
    Map towns(double zoom) => (jsonDecode(mapStyleAt(zoom)) as List)
        .cast<Map>()
        .lastWhere((rule) => rule['featureType'] == 'landscape.man_made');
    expect(towns(13.5)['stylers'], [{'visibility': 'off'}]);
    expect(towns(15.5)['stylers'], [{'visibility': 'off'}]);
    expect(towns(17)['stylers'], [{'color': '#e8e4dc'}]);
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
