import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/month_guide_models.dart';
import 'package:travelhues_mapp/features/planner/month_guide_screen.dart';
import 'package:travelhues_mapp/features/planner/month_guides_rail.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/widgets/route_map.dart';

/// What the API answered for Hanoi on a trial run, with numbers we set.
final _sample = jsonDecode(
  File('test/fixtures/month_guide.json').readAsStringSync(),
) as Map<String, dynamic>;

class _Planner extends PlannerRepository {
  _Planner({this.change = const {}}) : super(Dio());
  final Map<String, dynamic> change;
  final asked = <String>[];

  @override
  Future<MonthGuide> monthGuide(String id) async => MonthGuide.fromJson({
    ...(_sample['guide'] as Map).cast<String, dynamic>(),
    ...change,
  });
  @override
  Future<PlacePhoto?> placePhoto(PlaceAsk ask) async => null;
  @override
  Future<NearbyPlaces> nearby(NearbyAsk ask) async {
    asked.add('${ask.want} ${ask.place} ${ask.destination}');
    return NearbyPlaces.fromJson({
      'place': ask.place,
      'source': 'google',
      'items': [
        {
          'placeId': ask.want,
          'name': 'Popular ${ask.want}',
          'rating': 4.6,
          'ratingCount': 900,
          'bookAt': <Map<String, dynamic>>[],
        },
      ],
    }, sold: !ask.food);
  }
}

Future<List<String>> _open(
  WidgetTester tester,
  Widget child, {
  _Planner? planner,
}) async {
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      for (final path in ['/best/:id', '/trips/new'])
        GoRoute(
          path: path,
          builder: (_, state) {
            went.add('${state.uri}');
            return const SizedBox();
          },
        ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  return went;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tab(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.widgetWithText(HueChip, name));
  await tester.tap(find.widgetWithText(HueChip, name));
  await _settle(tester);
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  const screen = MonthGuideScreen(id: 'hanoi-2027-01');

  testWidgets('Home shows the month\u2019s places and opens one', (
    tester,
  ) async {
    final month = MonthGuides.fromJson(
      (_sample['list'] as Map).cast<String, dynamic>(),
    );
    final went = await _open(
      tester,
      Scaffold(body: MonthGuidesRail(month: month)),
    );
    expect(find.text('Best places in January'), findsOneWidget);
    expect(find.text('Dry, 20° by day'), findsOneWidget);
    expect(find.text('Trending'), findsOneWidget);
    await tester.tap(find.text('Hanoi'));
    await _settle(tester);
    expect(went, ['/best/hanoi-2027-01']);
  });

  testWidgets('opens on the map, the year, festivals and need to know', (
    tester,
  ) async {
    await _open(tester, screen);
    expect(find.text('Vietnam, best in January'), findsOneWidget);
    expect(find.text('18% more people reading about it'), findsOneWidget);
    expect(
      tester.widget<RouteMap>(find.byType(RouteMap)).points,
      hasLength(14),
    );
    await _tab(tester, 'Food');
    expect(tester.widget<RouteMap>(find.byType(RouteMap)).points, hasLength(4));
    expect(find.textContaining('January: dry'), findsOneWidget);
    expect(find.text('Festivals and holidays'), findsOneWidget);
    expect(find.text('Need to know'), findsOneWidget);
    // Every line says where it is from, and the licence is there.
    expect(find.text('UK government travel advice'), findsWidgets);
    expect(find.textContaining('CC BY-SA 4.0'), findsOneWidget);
    expect(find.text('Wikivoyage: Vietnam'), findsNothing);
    await tester.tap(find.text('See all 4 sources'));
    await tester.pump();
    expect(find.text('Wikivoyage: Vietnam'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on a month says what it is like', (tester) async {
    await _open(tester, screen);
    await tester.tap(find.text('S').last);
    await _settle(tester);
    expect(find.textContaining('September: showers most days'), findsOneWidget);
    expect(find.textContaining('24° to 31°'), findsOneWidget);
  });

  testWidgets('transport says how easy it is, and when it runs', (
    tester,
  ) async {
    await _open(tester, screen);
    await _tab(tester, 'Get around');
    expect(
      find.text('Without your own vehicle: some planning'),
      findsOneWidget,
    );
    expect(find.text('Metro lines'), findsNothing);
    expect(find.byIcon(Icons.subway_rounded), findsOneWidget);
    expect(find.textContaining('every 25 min'), findsOneWidget);
    expect(find.text('Need to know'), findsNothing);
  });

  testWidgets('scams come first under Stay safe, and none is said plainly', (
    tester,
  ) async {
    await _open(tester, screen);
    await _tab(tester, 'Stay safe');
    expect(find.text('Scam alerts'), findsOneWidget);
    expect(find.text('Bogus Taxi Touts'), findsOneWidget);
    expect(find.text('Also take care'), findsOneWidget);
  });

  testWidgets('a guide without scams or festivals says so', (tester) async {
    await _open(
      tester,
      screen,
      planner: _Planner(change: {'scams': [], 'festivals': [], 'climate': {}}),
    );
    expect(find.textContaining('We found no festival in January'), findsOne);
    await _tab(tester, 'Stay safe');
    expect(find.textContaining('does not mean there are none'), findsOne);
  });

  testWidgets('trending, food, and live places to eat, do and stay', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, screen, planner: planner);
    expect(planner.asked, isEmpty);
    await _tab(tester, 'See and eat');
    expect(find.text('Trending now'), findsOneWidget);
    expect(find.text('42% more readers'), findsOneWidget);
    expect(find.text('9,400 readers'), findsOneWidget);
    expect(find.text('Food to try'), findsOneWidget);
    expect(find.text('Popular places to eat in Hanoi'), findsOneWidget);
    expect(find.text('Hours and reviews'), findsOneWidget);
    expect(planner.asked, [
      'eat Hanoi Vietnam',
      'do Hanoi Vietnam',
      'stay Hanoi Vietnam',
    ]);
  });

  testWidgets('plans a trip there', (tester) async {
    final went = await _open(tester, screen);
    await tester.tap(find.text('Plan a trip here'));
    await _settle(tester);
    expect(
      Uri.parse(went.single).queryParameters['wish'],
      'A trip to Hanoi, Vietnam in January',
    );
  });

  testWidgets('fits a small phone with large letters', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, screen);
    tester.view.physicalSize = const Size(320, 6000);
    await _settle(tester);
    for (final tab in ['Get around', 'Stay safe', 'See and eat', 'Overview']) {
      await _tab(tester, tab);
      expect(tester.takeException(), isNull, reason: tab);
    }
  });
}
