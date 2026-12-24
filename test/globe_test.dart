import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/widgets/globe.dart';
import 'package:travelhues_mapp/shared/widgets/route_map.dart';

const _bangkok = (lat: 13.75, lng: 100.5), _phuket = (lat: 7.88, lng: 98.39);

Widget _app(Widget child, {bool still = false}) => ProviderScope(
  child: MaterialApp(
    builder: (context, page) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: page!,
    ),
    home: Scaffold(body: child),
  ),
);

RouteMap _map({String globe = 'trip a', MapPilot? pilot}) => RouteMap(
  connected: false,
  onSelect: (_) {},
  globe: globe,
  pilot: pilot,
  points: const [
    RouteMapPoint(
      id: 'a',
      lat: 13.75,
      lng: 100.5,
      label: 'Bangkok',
      area: true,
    ),
    RouteMapPoint(id: 'b', lat: 7.88, lng: 98.39, label: 'Phuket', area: true),
  ],
);

void main() {
  setUp(forgetGlobes);
  final land = GlobeLand.read(File(GlobeLand.asset).readAsStringSync());

  test('the place in the middle faces us, the far side does not', () {
    final view = GlobeView(_bangkok);
    final (x, y, z) = view.of(_bangkok);
    expect(x, closeTo(0, 1e-9));
    expect(y, closeTo(0, 1e-9));
    expect(z, closeTo(1, 1e-9));
    // North is up, east is right.
    expect(view.of((lat: 20, lng: 100.5)).$2, lessThan(0));
    expect(view.of((lat: 13.75, lng: 110)).$1, greaterThan(0));
    expect(view.of((lat: -13.75, lng: -79.5)).$3, closeTo(-1, 1e-9));
  });

  test('the globe is as large as the map when it hands over', () {
    for (final zoom in [2.0, 4.5]) {
      // Half a degree to the north and to the east, on both.
      final r = globeRadius(zoom, _bangkok.lat);
      final view = GlobeView(_bangkok);
      final world = 256 * math.pow(2, zoom);
      double mercator(double lat) =>
          math.log(math.tan(math.pi / 4 + lat * math.pi / 360));
      expect(
        view.of((lat: _bangkok.lat, lng: _bangkok.lng + 0.5)).$1 * r,
        closeTo(0.5 / 360 * world, 0.02),
      );
      expect(
        -view.of((lat: _bangkok.lat + 0.5, lng: _bangkok.lng)).$2 * r,
        closeTo(
          (mercator(_bangkok.lat + 0.5) - mercator(_bangkok.lat)) /
              (2 * math.pi) *
              world,
          0.05,
        ),
      );
    }
  });

  test('land is land and sea is sea, from every side', () {
    const dry = [
      (lat: 24.0, lng: 78.0),
      (lat: 62.0, lng: 100.0),
      (lat: 20.0, lng: 10.0),
      (lat: -10.0, lng: -55.0),
      (lat: 40.0, lng: -100.0),
      (lat: -25.0, lng: 135.0),
      (lat: -80.0, lng: 60.0),
    ];
    const wet = [
      (lat: 0.0, lng: 75.0),
      (lat: 30.0, lng: -45.0),
      (lat: -30.0, lng: -10.0),
      (lat: 10.0, lng: -150.0),
      (lat: 35.0, lng: 165.0),
      (lat: -45.0, lng: 100.0),
    ];
    for (var lat = -60.0; lat <= 60; lat += 12) {
      for (var lng = -180.0; lng < 180; lng += 9) {
        final view = GlobeView((lat: lat, lng: lng));
        final path = GlobePainter.landInFront(land, view, Offset.zero, 1000);
        for (final (spots, isLand) in [(dry, true), (wet, false)]) {
          for (final s in spots) {
            final (x, y, z) = view.of(s);
            if (z < 0.15) continue;
            expect(
              path.contains(Offset(x, y) * 1000),
              isLand,
              reason: '$s seen from $lat, $lng',
            );
          }
        }
      }
    }
  });

  test('a line grows along its way', () {
    const path = [LatLng(0, 0), LatLng(0, 1), LatLng(0, 4)];
    expect(grownPath(path, 0), isEmpty);
    expect(grownPath(path, 1), path);
    final half = grownPath(path, 0.5);
    expect(half, hasLength(3));
    expect(half.last.longitude, closeTo(2, 1e-9));
  });

  test('the short way goes over the date line', () {
    final way = greatCircle((lat: 0, lng: 170), (lat: 0, lng: -170));
    expect(way.every((p) => p.lng.abs() >= 169.9), isTrue);
  });

  testWidgets('a trip comes down from the globe once', (tester) async {
    await tester.pumpWidget(_app(_map()));
    expect(find.byType(GlobeFlight), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(GlobeFlight), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(_map()));
    expect(find.byType(GlobeFlight), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('further down a page it waits until it is seen', (tester) async {
    Widget page() => _app(
      SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 1500),
            SizedBox(height: 190, child: _map()),
            const SizedBox(height: 900),
          ],
        ),
      ),
    );
    await tester.pumpWidget(page());
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(GlobeFlight), findsOneWidget);
    expect(tester.widget<GlobeFlight>(find.byType(GlobeFlight)).hold, isTrue);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -1250),
    );
    await tester.pump();
    expect(tester.widget<GlobeFlight>(find.byType(GlobeFlight)).hold, isFalse);
    await tester.pumpAndSettle();
    expect(find.byType(GlobeFlight), findsNothing);
  });

  testWidgets('a tap skips it, and less motion means none', (tester) async {
    await tester.pumpWidget(_app(_map()));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byType(GlobeFlight));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.byType(GlobeFlight), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(_map(globe: 'trip b'), still: true));
    expect(find.byType(GlobeFlight), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('the tour names every stop, and Stop ends it', (tester) async {
    final pilot = MapPilot();
    addTearDown(pilot.dispose);
    await tester.pumpWidget(_app(_map(globe: '', pilot: pilot)));
    await tester.pump();
    final names = <String?>[];
    pilot.addListener(() => names.add(pilot.at?.label));
    pilot.tour();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 4));
    expect(names, ['Bangkok', 'Phuket', null]);
    pilot.tour();
    await tester.pump(const Duration(seconds: 1));
    pilot.stop();
    await tester.pump(const Duration(seconds: 8));
    expect(names, ['Bangkok', 'Phuket', null, 'Bangkok', null]);
    // The globe again, on demand.
    pilot.globe();
    await tester.pump();
    expect(find.byType(GlobeFlight), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(GlobeFlight), findsNothing);
  });

  testWidgets('a cover drifts with the page and stays in its frame', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ListView(
          children: const [
            SizedBox(height: 300),
            SizedBox(
              height: 180,
              child: HueDrift(child: ColoredBox(color: Colors.red)),
            ),
            SizedBox(height: 1500),
          ],
        ),
      ),
    );
    Offset at() => tester.getTopLeft(
      find.descendant(
        of: find.byType(HueDrift),
        matching: find.byType(ColoredBox),
      ),
    );
    final frame = tester.getTopLeft(find.byType(HueDrift));
    final before = at().dy - frame.dy;
    expect(before, inInclusiveRange(-180 * 0.12, 0));
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pump();
    expect(
      at().dy - tester.getTopLeft(find.byType(HueDrift)).dy,
      greaterThan(before),
    );
  });

  // GLOBE_SHOTS=<folder> writes pictures of the flight, to look at.
  final shots = Platform.environment['GLOBE_SHOTS'];
  testWidgets('pictures of the flight', skip: shots == null, (tester) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (name, target, stops) in [
      ('trip', (lat: 10.8, lng: 99.4), [_bangkok, _phuket]),
      ('night', (lat: 10.8, lng: 99.4), [_bangkok, _phuket]),
      (
        'far',
        (lat: 28.0, lng: 113.0),
        <Spot>[(lat: 13.0, lng: 77.6), (lat: 37.5, lng: 127.0)],
      ),
    ]) {
      Hue.dark = name == 'night';
      addTearDown(() => Hue.dark = false);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: GlobeFlight(
              key: ValueKey(name),
              target: target,
              endRadius: globeRadius(name == 'far' ? 2.6 : 4.5, target.lat),
              stops: stops,
              land: land,
              onLand: () {},
              onDone: () {},
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        final box =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await box.toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/$name$i.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
        await tester.pump(const Duration(milliseconds: 380));
      }
      await tester.pumpAndSettle();
    }
  });
}
