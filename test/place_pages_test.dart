import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/places/place_for_trip.dart';
import 'package:travelhues_mapp/features/places/place_page_models.dart';
import 'package:travelhues_mapp/features/places/place_page_screen.dart';
import 'package:travelhues_mapp/features/places/place_parts.dart';
import 'package:travelhues_mapp/features/places/spot_map.dart';
import 'package:travelhues_mapp/features/planner/month_guide_models.dart';
import 'package:travelhues_mapp/features/planner/month_guides_rail.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/widgets/route_map.dart';

/// What the API answers for Hanoi and Vietnam, which we looked into, and for
/// Sapporo, which we did not. Shortened.
final _pages = jsonDecode(
  File('test/fixtures/place_pages.json').readAsStringSync(),
) as Map<String, dynamic>;

class _Planner extends PlannerRepository {
  _Planner({this.down = false}) : super(Dio());
  bool down;
  final asked = <String>[];

  /// Laid over the page of the fixture.
  Map<String, dynamic> more = const {};
  final added = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> found = const [];

  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson({
    'id': id,
    'days': [
      for (final (n, place) in [(1, 'Hanoi'), (2, 'Hanoi'), (3, 'Sapa')])
        {'n': n, 'label': 'Day $n', 'place': place, 'items': <Object>[]},
    ],
  });
  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) async {
    added.add(body);
    return plan(id);
  }

  @override
  Future<PlaceSearchResult> searchAround(
    String destination,
    String place,
    String q, {
    String kind = '',
  }) async => PlaceSearchResult.fromJson({
    'place': place,
    'source': 'google',
    'results': found,
  });

  @override
  Future<GuidePage> guidePage(
    String id, {
    GuideKind kind = GuideKind.place,
  }) async => down
      ? throw Exception('no')
      : GuidePage.fromJson(
          (_pages[kind == GuideKind.country
                      ? 'country'
                      : id == 'sapporo'
                      ? 'short'
                      : 'place']
                  as Map)
              .cast<String, dynamic>()
            ..addAll(more),
          kind: kind,
        );
  @override
  Future<String> askGuide(
    String id,
    String message, {
    GuideKind kind = GuideKind.place,
    List<({bool me, String text})> history = const [],
  }) async {
    if (down) throw Exception('no');
    asked.add('$id: $message (${history.length} before)');
    return 'Start at the lake.';
  }

  @override
  Future<PlacePhoto?> placePhoto(PlaceAsk ask) async => null;
  @override
  Future<NearbyPlaces> nearby(NearbyAsk ask) async {
    asked.add('${ask.want} near ${ask.place}, ${ask.destination}');
    return NearbyPlaces.fromJson({
      'place': ask.place,
      'source': 'google',
      'items': <Map<String, dynamic>>[],
    }, sold: !ask.food);
  }
}

Future<List<String>> _open(
  WidgetTester tester,
  Widget child, {
  _Planner? planner,
  Size size = const Size(390, 820),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      for (final path in ['/place/:id', '/country/:id', '/trips/new'])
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
  await tester.tap(find.byTooltip(name));
  await _settle(tester);
}

/// Down the page until it shows, clear of the bars over the top and the bottom.
Future<void> _to(WidgetTester tester, Finder what) async {
  final page = find.byType(CustomScrollView);
  for (var i = 0; i < 40; i++) {
    if (what.evaluate().isNotEmpty) {
      final y = tester.getCenter(what.first).dy;
      if (y > 170 && y < 560) break;
    }
    await tester.drag(page, const Offset(0, -160));
    await tester.pump(const Duration(milliseconds: 200));
  }
  await _settle(tester);
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  const hanoi = PlacePageScreen(id: 'hanoi', month: 2);
  const vietnam = PlacePageScreen(id: 'vietnam', kind: GuideKind.country);

  testWidgets('a place opens on its map with the best of it below', (
    tester,
  ) async {
    final went = await _open(tester, hanoi);
    expect(find.text('The best of Hanoi'), findsOneWidget);
    expect(find.text('Hoan Kiem Lake'), findsWidgets);
    final map = tester.widget<RouteMap>(find.byType(RouteMap));
    expect(map.points, isNotEmpty);
    // Dots in the colour of their kind, without names.
    expect(map.points.every((p) => p.dot != null && !p.named), isTrue);
    expect(map.live, isTrue);
    expect(map.connected, isFalse);
    // Only the open tab says its name.
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Food'), findsNothing);
    await tester.tap(find.text('Vietnam'));
    await _settle(tester);
    expect(went, ['/country/vietnam']);
  });

  testWidgets('a dot brings its card, and the cards move the map', (
    tester,
  ) async {
    await _open(tester, hanoi);
    RouteMap map() => tester.widget<RouteMap>(find.byType(RouteMap));
    expect(find.byType(SpotDeck), findsNothing);
    map().onSelect(map().points[1].id);
    await _settle(tester);
    expect(find.byType(SpotDeck), findsOneWidget);
    expect(map().active, map().points[1].id);
    await tester.drag(find.byType(SpotDeck), const Offset(-330, 0));
    await _settle(tester);
    expect(map().active, map().points[2].id);
    // One kind at a time.
    final all = map().points.length;
    await tester.tap(
      find.descendant(of: find.byType(SpotKinds), matching: find.text('Food')),
    );
    await _settle(tester);
    expect(map().points.length, lessThan(all));
    expect(map().points.every((p) => p.dot == foodColor), isTrue);
  });

  testWidgets('pulled up, the way back to the map shows', (tester) async {
    await _open(tester, hanoi);
    double top() => tester.getTopLeft(find.byType(CustomScrollView)).dy;
    final low = top();
    expect(low, greaterThan(300));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await _settle(tester);
    expect(top(), 60);
    await tester.tap(find.text('Map'));
    await _settle(tester);
    expect(top(), closeTo(low, 1));
  });

  testWidgets('the month someone came for is open, others are a tap away', (
    tester,
  ) async {
    await _open(tester, hanoi);
    await _to(tester, find.textContaining('Going in'));
    expect(find.text('Going in February?'), findsOneWidget);
    await tester.tap(find.widgetWithText(HueChip, 'January'));
    await _settle(tester);
    expect(find.text('Going in January?'), findsOneWidget);
  });

  testWidgets('each tab has its own part, from the top', (tester) async {
    final planner = _Planner();
    await _open(tester, hanoi, planner: planner);
    await _to(tester, find.textContaining('Going in'));
    await _tab(tester, 'See and do');
    expect(find.text('What to see'), findsOneWidget);
    await _to(tester, find.text('Things to do'));
    await _tab(tester, 'Food');
    expect(find.text('Food to try'), findsOneWidget);
    expect(find.text('Vegetarian'), findsWidgets);
    await _tab(tester, 'Stay');
    expect(find.text('Where to stay'), findsOneWidget);
    await _tab(tester, 'Get around');
    expect(find.textContaining('Without your own vehicle'), findsOneWidget);
    await _tab(tester, 'Tips');
    expect(find.text('Good to know'), findsOneWidget);
    await _to(tester, find.text('Scam alerts'));
    expect(find.text('Scam alerts'), findsOneWidget);
  });

  testWidgets('something to do opens with where to book it', (tester) async {
    await _open(tester, hanoi);
    await _tab(tester, 'See and do');
    await _to(tester, find.text('Old Quarter street food walk'));
    await tester.tap(find.text('Old Quarter street food walk'));
    await _settle(tester);
    expect(find.text('TOURS AND TICKETS ON'), findsOneWidget);
    expect(find.textContaining('GetYourGuide'), findsWidgets);
    expect(find.textContaining('commission'), findsWidgets);
  });

  testWidgets('a country shows its places and its months', (tester) async {
    final spoken = tester.ensureSemantics();
    final went = await _open(tester, vietnam);
    expect(find.text('The best of Vietnam'), findsOneWidget);
    expect(tester.widget<RouteMap>(find.byType(RouteMap)).points, hasLength(8));
    await _to(tester, find.text('When to go'));
    expect(find.text('March to April and October to November'), findsOneWidget);
    expect(find.bySemanticsLabel('March: best'), findsOneWidget);
    spoken.dispose();
    await _tab(tester, 'Places');
    await tester.tap(find.text('Hoi An'));
    await _settle(tester);
    expect(went, ['/place/hoi-an']);
  });

  testWidgets('a place we did not look into says so, and still helps', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, const PlacePageScreen(id: 'sapporo'), planner: planner);
    expect(find.text('The best of Sapporo'), findsNothing);
    await _tab(tester, 'Tips');
    expect(find.textContaining('We have not looked into this'), findsOneWidget);
    await _tab(tester, 'Stay');
    expect(planner.asked, contains('stay near Sapporo, Japan'));
  });

  testWidgets('says which notes are for the whole country, and leads to the island', (
    tester,
  ) async {
    final planner = _Planner()
      ..more = {
        'within': {'id': 'bali', 'name': 'Bali'},
        'wide': {
          'name': 'Indonesia',
          'parts': ['know'],
        },
        'know': [
          {
            'title': 'Cover up in temples',
            'text': 'Bring a sarong.',
            'source': {'label': 'Wikivoyage', 'url': 'https://example.org'},
          },
        ],
      };
    final went = await _open(
      tester,
      const PlacePageScreen(id: 'sapporo'),
      planner: planner,
    );
    expect(find.textContaining('for all of Indonesia'), findsOneWidget);
    await _to(tester, find.text('Explore all of Bali'));
    await tester.tap(find.text('Explore all of Bali'));
    await _settle(tester);
    expect(went, ['/place/bali']);
  });

  testWidgets('from a trip, a sight goes onto one of its days', (tester) async {
    final planner = _Planner()
      ..found = [
        {'placeId': 'g9', 'name': 'Hoan Kiem Lake Hotel', 'lat': 10.8, 'lng': 106.6},
        {'placeId': 'g1', 'name': 'Hoan Kiem Lake', 'lat': 21.0288, 'lng': 105.8525},
      ];
    await _open(
      tester,
      const ForTrip(planId: 'p1', day: 2, town: 'Hanoi', child: hanoi),
      planner: planner,
    );
    // They have a trip already.
    expect(find.bySemanticsLabel('Plan a trip here'), findsNothing);
    await _to(tester, find.text('Hoan Kiem Lake'));
    await tester.tap(find.text('Hoan Kiem Lake').first);
    await _settle(tester);
    await tester.tap(find.text('Add to a day'));
    await _settle(tester);
    expect(find.text('IN HANOI'), findsOneWidget);
    await tester.tap(find.textContaining('Day 2').last);
    await _settle(tester);
    // The hotel of the same name is in another city.
    expect(planner.added.single, containsPair('day', 2));
    expect(planner.added.single['title'], 'Hoan Kiem Lake');
    expect((planner.added.single['place'] as Map)['placeId'], 'g1');
    expect(find.text('Add to a day'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Niya answers about the page, and remembers the talk', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, hanoi, planner: planner);
    await tester.tap(find.textContaining('Ask Niya', findRichText: true));
    await _settle(tester);
    planner.asked.clear();
    await tester.tap(find.text('Where should I stay the first time?'));
    await _settle(tester);
    expect(find.text('Start at the lake.'), findsOneWidget);
    planner.down = true;
    await tester.enterText(find.byType(TextField), 'And then?');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await _settle(tester);
    planner.down = false;
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(planner.asked, [
      'hanoi: Where should I stay the first time? (0 before)',
      'hanoi: And then? (2 before)',
    ]);
    expect(find.text('And then?'), findsOneWidget);
  });

  testWidgets('plans a trip from a place and from a country', (tester) async {
    var went = await _open(tester, hanoi);
    await tester.tap(find.bySemanticsLabel('Plan a trip here'));
    await _settle(tester);
    expect(
      Uri.parse(went.single).queryParameters['wish'],
      'A trip to Hanoi, Vietnam in February',
    );
    await tester.pumpWidget(const SizedBox());
    went = await _open(tester, vietnam);
    await tester.tap(find.bySemanticsLabel('Plan a trip here'));
    await _settle(tester);
    expect(Uri.parse(went.single).queryParameters['to'], 'Vietnam');
  });

  testWidgets('says when it cannot load, and tries again', (tester) async {
    final planner = _Planner(down: true);
    await _open(tester, hanoi, planner: planner);
    planner.down = false;
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(find.text('The best of Hanoi'), findsOneWidget);
  });

  testWidgets('Home shows each month, and opens the page of a place', (
    tester,
  ) async {
    Map<String, dynamic> card(String id, String place, String page) => {
      'id': id,
      'place': place,
      'country': 'Vietnam',
      'cover': 'halong',
      'page': page,
    };
    final first = {
      'name': 'January',
      'guides': [card('hanoi-2027-01', 'Hanoi', 'hanoi')],
    };
    final went = await _open(
      tester,
      Scaffold(
        body: MonthGuidesRail(
          month: MonthGuides.fromJson({
            ...first,
            'months': [
              first,
              {
                'name': 'February',
                'guides': [
                  card('hue-2027-02', 'Hue', ''),
                  card('da-nang-2027-02', 'Da Nang', 'da-nang'),
                ],
              },
            ],
          }),
        ),
      ),
    );
    expect(find.text('Hanoi'), findsOneWidget);
    await tester.tap(find.widgetWithText(HueChip, 'February'));
    await _settle(tester);
    expect(find.text('Best places in February'), findsOneWidget);
    expect(find.text('Hanoi'), findsNothing);
    await tester.tap(find.text('Hue'));
    await _settle(tester);
    // Not looked into ourselves: a shorter page.
    expect(went, ['/place/hue?month=2']);
  });

  testWidgets('fits a small phone with large letters', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, hanoi, size: const Size(320, 640));
    for (final tab in [
      'See and do',
      'Food',
      'Stay',
      'Get around',
      'Tips',
      'Overview',
    ]) {
      await _tab(tester, tab);
      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull, reason: tab);
    }
  });
}
