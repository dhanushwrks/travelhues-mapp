import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/discover/discover_screen.dart';
import 'package:travelhues_mapp/features/discover/smart_search.dart';
import 'package:travelhues_mapp/features/india/india_models.dart';
import 'package:travelhues_mapp/features/india/india_parts.dart';
import 'package:travelhues_mapp/features/places/place_page_models.dart';
import 'package:travelhues_mapp/features/planner/month_guide_models.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/shared/content_repository.dart';
import 'package:travelhues_mapp/shared/models/person.dart';

class _Planner extends PlannerRepository {
  _Planner({this.fails = false}) : super(Dio());
  final bool fails;
  final asked = <CatalogQuery>[];
  final smart = <String>[];

  @override
  Future<SmartFinds> smartSearch(String q) async {
    smart.add(q);
    if (q == 'broken search') throw DioException(requestOptions: RequestOptions());
    return SmartFinds.fromJson({
      'results': [
        if (q == 'quiet beaches' || q == 'goa') ...[
          {'kind': 'sight', 'item': {'stateId': 'goa', 'state': 'Goa', 'name': 'Palolem Beach', 'text': 'A curved bay with calm water.'}},
          {'kind': 'state', 'item': {'id': 'goa', 'name': 'Goa', 'culture': 'Beaches, churches and carnival'}},
          {'kind': 'place', 'item': {'id': 'koh-lanta', 'place': 'Koh Lanta', 'country': 'Thailand', 'beach': true}},
          {'kind': 'country', 'item': {'id': 'thailand', 'name': 'Thailand', 'cover': 'bangkok', 'tagline': 'Temples, hills and islands'}},
          {'kind': 'trip', 'item': {'id': 't9', 'title': 'Slow days by the sea', 'country': 'Thailand', 'cover': 'krabi', 'days': 5}},
          {'kind': 'something new', 'item': {'id': 'x'}},
        ],
      ],
    });
  }

  T _or<T>(T value) => fails
      ? throw DioException(requestOptions: RequestOptions())
      : value;

  @override
  Future<GuideList> guideList() async => _or(
    GuideList.fromJson({
      'countries': [
        {'id': 'thailand', 'name': 'Thailand', 'cover': 'bangkok', 'tagline': 'Temples, hills and islands'},
      ],
      'places': [
        {'id': 'ayutthaya', 'place': 'Ayutthaya', 'country': 'Thailand', 'best': 'November to February', 'full': false},
        {'id': 'phuket', 'place': 'Phuket', 'country': 'Thailand', 'tagline': 'Beaches and old streets', 'beach': true, 'full': true},
        {'id': 'kochi', 'place': 'Kochi', 'country': 'Kerala', 'tagline': 'Fishing nets and spice lanes', 'full': true},
      ],
    }),
  );

  @override
  Future<List<IndiaState>> indiaStates() async => _or(const [
    IndiaState(id: 'kerala', name: 'Kerala', region: 'South', culture: 'Kathakali, houseboats and Onam', next: 'Pongal in January', places: 12),
    IndiaState(id: 'goa', name: 'Goa', region: 'West', culture: 'Beaches, churches and carnival', places: 10),
  ]);

  @override
  Future<List<IndiaPlace>> indiaPlaces() async => [
    IndiaPlace.fromJson({'stateId': 'goa', 'state': 'Goa', 'name': 'Fort Aguada'}),
  ];

  @override
  Future<List<TripReel>> reels([String country = '']) async => _or([
    for (final id in ['a', 'b', 'c'])
      TripReel.fromJson({
        'id': id,
        'source': 'instagram',
        'link': 'https://www.instagram.com/reel/$id/',
        'trip': {'id': 't$id', 'title': 'Trip $id', 'country': 'Thailand', 'cover': 'krabi', 'days': 5},
      }),
  ]);

  @override
  Future<MonthGuides> monthGuides() async => MonthGuides.fromJson(const {});

  @override
  Future<List<TripCard>> catalog(CatalogQuery q) async {
    asked.add(q);
    return const [];
  }
}

class _Content extends ContentRepository {
  _Content() : super(Dio());
  final asked = <String>[];

  @override
  Future<CreatorsPage> loadCreators({
    String q = '',
    String? country,
    int page = 1,
    int limit = 12,
    String ask = '',
  }) async {
    asked.add(q);
    return CreatorsPage(
      items: [
        if (q.isEmpty || 'maya'.contains(q.toLowerCase()))
          const CreatorListItem(
            username: 'maya',
            displayName: 'Maya Iyer',
            avatarUrl: '',
            coverUrl: '',
            blurb: 'Slow trips in Thailand',
            stories: 0,
          ),
      ],
      total: 1,
      page: 1,
      limit: 24,
      hasMore: false,
    );
  }
}

Future<({_Planner planner, _Content content, List<String> went})> _open(
  WidgetTester tester, {
  Widget screen = const DiscoverScreen(),
  bool fails = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final planner = _Planner(fails: fails);
  final content = _Content();
  final went = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        plannerRepositoryProvider.overrideWithValue(planner),
        contentRepositoryProvider.overrideWithValue(content),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => screen),
            GoRoute(
              path: '/:rest(.*)',
              builder: (_, s) {
                went.add('${s.uri}');
                return const Scaffold(body: Text('there'));
              },
            ),
          ],
        ),
      ),
    ),
  );
  await _settle(tester);
  return (planner: planner, content: content, went: went);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder at) async {
  await tester.scrollUntilVisible(
    at,
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('places: states by region, countries, and towns by country', (
    tester,
  ) async {
    final it = await _open(tester);
    expect(find.text('Trip b'), findsOneWidget);
    await _scrollTo(tester, find.text('West'));
    expect(find.text('Explore India'), findsOneWidget);
    expect(find.byType(StateCard), findsNWidgets(2));
    await tester.ensureVisible(find.text('West'));
    await _settle(tester);
    await tester.tap(find.text('West'));
    await _settle(tester);
    expect(find.byType(StateCard), findsOneWidget);
    expect(find.text('Goa'), findsOneWidget);

    await _scrollTo(tester, find.text('Beaches and old streets'));
    // The ones written in full come first.
    expect(
      tester.getTopLeft(find.text('Phuket')).dx,
      lessThan(tester.getTopLeft(find.text('Kochi')).dx),
    );
    await tester.tap(find.text('India'));
    await _settle(tester);
    expect(find.text('Phuket'), findsNothing);
    await tester.tap(find.text('Kochi'));
    await _settle(tester);
    expect(it.went, ['/place/kochi']);
  });

  testWidgets('a video on Discover opens full screen, from that one', (
    tester,
  ) async {
    final it = await _open(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Video for the trip Trip b')));
    await _settle(tester);
    expect(it.went, ['/watch?start=b']);
  });

  testWidgets('one search finds places, creators and trips', (tester) async {
    final it = await _open(tester);
    await tester.enterText(find.byType(TextField), 'ma');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'maya');
    await _settle(tester);
    expect(it.content.asked, ['maya']);
    expect(it.planner.asked.single.q, 'maya');
    expect(find.text('Maya Iyer'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'agu');
    await _settle(tester);
    expect(find.text('Fort Aguada'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'goa');
    await _settle(tester);
    await tester.tap(find.text('Beaches, churches and carnival'));
    await _settle(tester);
    expect(it.went, ['/state/goa']);
  });

  testWidgets('words that are no name find places and trips that fit', (
    tester,
  ) async {
    final it = await _open(tester);
    await tester.enterText(find.byType(TextField), 'quiet');
    await tester.pump(const Duration(milliseconds: 360));
    await tester.enterText(find.byType(TextField), 'quiet beaches');
    // Frames as close together as on a phone.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _settle(tester);
    // Not for what they had typed so far.
    expect(it.planner.smart, ['quiet beaches']);
    expect(find.text('Places that fit'), findsOneWidget);
    expect(find.text('Palolem Beach'), findsOneWidget);
    expect(find.text('Slow days by the sea'), findsOneWidget);
    expect(find.textContaining('Nothing for'), findsNothing);
    await tester.tap(find.text('Goa').last);
    await _settle(tester);
    expect(it.went, ['/state/goa']);
  });

  testWidgets('a name comes first and is not shown twice', (tester) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), 'goa');
    await _settle(tester);
    expect(find.text('Also fits'), findsOneWidget);
    expect(find.text('Beaches, churches and carnival'), findsOneWidget);
    expect(find.text('Palolem Beach'), findsOneWidget);
  });

  testWidgets('names are still found when the search by meaning is down', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), 'broken search');
    await _settle(tester);
    expect(find.textContaining('Nothing for'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('nothing found offers a trip there', (tester) async {
    final it = await _open(tester);
    await tester.enterText(find.byType(TextField), 'Oslo');
    await _settle(tester);
    expect(find.textContaining('Nothing for'), findsOneWidget);
    await tester.tap(find.text('Plan my own trip'));
    await _settle(tester);
    expect(it.went, ['/trips/new?to=Oslo']);
  });

  testWidgets("a link to creators' trips opens them, creators have a tab", (
    tester,
  ) async {
    final it = await _open(
      tester,
      screen: const DiscoverScreen(source: 'Creators'),
    );
    expect(it.planner.asked.single.source, 'Creators');
    expect(find.text('No trips like that yet'), findsOneWidget);
    await tester.tap(find.text('By anyone'));
    await _settle(tester);
    expect(it.planner.asked.last.source, 'All');
    await tester.tap(find.text('Creators'));
    await _settle(tester);
    await tester.tap(find.text('Maya Iyer'));
    await _settle(tester);
    expect(it.went, ['/u/maya']);
  });

  testWidgets('says so when the places do not load', (tester) async {
    await _open(tester, fails: true);
    expect(find.text('Try again'), findsOneWidget);
  });
}
