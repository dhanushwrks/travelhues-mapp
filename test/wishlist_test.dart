import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/saved_screen.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/planner/plan_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/reels/reels_repository.dart';
import 'package:travelhues_mapp/features/reels/wishlist.dart';
import 'package:travelhues_mapp/shared/models/people.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

Map<String, dynamic> _kept(
  String id,
  String name,
  String category, {
  String city = 'Seoul',
  String country = 'Korea',
  String reel = '',
}) => {
  'id': id,
  'googlePlaceId': 'g_$id',
  'name': name,
  'category': category,
  'lat': 37.5,
  'lng': 127.0,
  'city': city,
  'countryName': country,
  'savedReelId': reel,
};

class _Reels extends ReelsRepository {
  _Reels([this.rows = const []]) : super(Dio());
  final List<Map<String, dynamic>> rows;
  final wished = <Map<String, dynamic>>[];
  final dropped = <String>[];
  bool offline = false;

  @override
  Future<List<Reel>> mine() async => const [];
  @override
  Future<List<KeptPlace>> places() async => [
    for (final w in wished) _made(w),
    for (final r in rows) KeptPlace.fromJson(r),
  ];
  KeptPlace _made(Map<String, dynamic> w) => KeptPlace.fromJson({
    ...w,
    'id': 'new ${w['name']}',
    'city': w['place'],
    'countryName': w['destination'],
  });
  @override
  Future<KeptPlace> savePlace(Map<String, dynamic> wish) async {
    if (offline) throw Exception('offline');
    wished.add(wish);
    return _made(wish);
  }

  @override
  Future<void> removePlace(String id) async => dropped.add(id);
}

final _plan = {
  'id': 'p1',
  'title': 'Seoul and Busan',
  'destination': 'Korea',
  'cover': 'seoul',
  'places': ['Seoul', 'Busan'],
  'dateRange': '6 to 10 Mar',
  'daysToGo': 20,
  'nights': 3,
  'travellers': 2,
  'share': {'role': 'owner', 'people': []},
  'todo': [
    {
      'kind': 'Stay',
      'title': 'Stay in Seoul',
      'place': 'Seoul',
      'day': 1,
      'nights': 2,
    },
  ],
  'days': [
    for (final (i, town) in ['Seoul', 'Seoul', 'Busan'].indexed)
      {
        'n': i + 1,
        'place': town,
        'country': 'Korea',
        'label': 'Day ${i + 1}',
        'items': [],
      },
  ],
};

class _Planner extends PlannerRepository {
  _Planner() : super(Dio());
  final added = <Map<String, dynamic>>[];

  Map<String, dynamic> get _now => {
    ..._plan,
    'days': [
      for (final d in _plan['days']! as List)
        {
          ...(d as Map).cast<String, dynamic>(),
          'items': [
            for (final (i, a) in added.indexed)
              if (a['day'] == d['n']) {...a, 'id': 'i$i'},
          ],
        },
    ],
  };

  @override
  Future<List<TripCard>> savedTrips() async => const [];
  @override
  Future<List<PlanSummary>> myPlans() async => [PlanSummary.fromJson(_plan)];
  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson(_now);
  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) {
    added.add(body);
    return plan(id);
  }
}

class _NoAuth extends Fake implements AuthRepository {}

class _People extends PeopleRepository {
  _People() : super(Dio(), _NoAuth());
  @override
  Future<List<ContentMark>> loadMarks() async => const [];
}

class _Session extends SessionController {
  _Session(this.on);
  final bool on;
  static const asha = Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    username: 'asha',
    displayName: 'Asha Rao',
  );
  @override
  Future<Session?> build() async => on ? asha : null;
  void come() => state = const AsyncData(asha);
}

const _market = Wish(
  name: 'Gwangjang Market',
  category: 'food',
  town: 'Seoul',
  country: 'Korea',
  lat: 37.57,
  lng: 126.99,
);

Future<ProviderContainer> _open(
  WidgetTester tester,
  Widget child, {
  _Reels? reels,
  _Planner? planner,
  bool signedIn = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => child)],
    errorBuilder: (_, state) => Scaffold(body: Text('went ${state.uri}')),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(() => _Session(signedIn)),
        reelsRepositoryProvider.overrideWithValue(reels ?? _Reels()),
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
        peopleRepositoryProvider.overrideWithValue(_People()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  return ProviderScope.containerOf(tester.element(find.byType(Navigator).last));
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder at) async {
  await tester.ensureVisible(at);
  await tester.pump();
  await tester.tap(at);
  await _settle(tester);
}

const _heart = Scaffold(body: Center(child: SaveHeart(_market)));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('knows the same place by its Google id, else by name and town', () {
    KeptPlace kept(String id, String name, String city) => KeptPlace(
      id: '1',
      category: 'food',
      city: city,
      place: ReelMatch(placeId: id, name: name),
    );
    const byId = Wish(
      name: 'Market',
      category: 'food',
      town: 'Seoul',
      country: 'Korea',
      placeId: 'g1',
    );
    expect(byId.isThis(kept('g1', 'Another name', 'Busan')), isTrue);
    expect(byId.isThis(kept('g2', 'Market', 'Seoul')), isFalse);
    expect(_market.isThis(kept('g2', 'gwangjang market', 'seoul')), isTrue);
    expect(_market.isThis(kept('g2', 'Gwangjang Market', 'Busan')), isFalse);
  });

  testWidgets('the heart saves, takes out again, and can be undone', (
    tester,
  ) async {
    final reels = _Reels();
    await _open(tester, _heart, reels: reels);
    await _tap(tester, find.byTooltip('Save Gwangjang Market'));
    expect(reels.wished.single, {
      'name': 'Gwangjang Market',
      'category': 'food',
      'place': 'Seoul',
      'destination': 'Korea',
      'lat': 37.57,
      'lng': 126.99,
    });
    expect(find.textContaining('Saved for later'), findsOneWidget);
    await _tap(tester, find.byTooltip('Remove Gwangjang Market from Saved'));
    expect(reels.dropped, ['new Gwangjang Market']);
    expect(find.byTooltip('Save Gwangjang Market'), findsOneWidget);
    await _tap(tester, find.text('Undo'));
    expect(reels.wished, hasLength(2));
    expect(
      find.byTooltip('Remove Gwangjang Market from Saved'),
      findsOneWidget,
    );
  });

  testWidgets('a heart that could not be saved is empty again', (tester) async {
    await _open(tester, _heart, reels: _Reels()..offline = true);
    await _tap(tester, find.byTooltip('Save Gwangjang Market'));
    expect(find.byTooltip('Save Gwangjang Market'), findsOneWidget);
    expect(find.textContaining('Saved for later'), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('signed out: sign in first, then it is saved', (tester) async {
    final reels = _Reels();
    final container = await _open(
      tester,
      _heart,
      reels: reels,
      signedIn: false,
    );
    await _tap(tester, find.byTooltip('Save Gwangjang Market'));
    expect(find.text('went /login/user?next=%2F'), findsOneWidget);
    expect(reels.wished, isEmpty);
    (container.read(sessionProvider.notifier) as _Session).come();
    await _settle(tester);
    await container.read(keptPlacesProvider.future);
    expect(reels.wished.single['name'], 'Gwangjang Market');
  });

  final mine = [
    _kept('1', 'Hotel Skypark', 'stay'),
    _kept('2', 'Gwangjang Market', 'food'),
    _kept('3', 'Hanok cooking class', 'activity'),
    _kept('4', 'Haeundae Beach', 'sightseeing', city: 'Busan'),
    _kept(
      '5',
      'Railay Beach',
      'sightseeing',
      city: 'Krabi',
      country: 'Thailand',
    ),
  ];

  testWidgets('a country has its places by kind and by town', (tester) async {
    final reels = _Reels(mine);
    await _open(
      tester,
      const SavedCountryScreen(country: 'Korea'),
      reels: reels,
    );
    expect(find.text('Seoul'), findsOneWidget);
    expect(find.text('Railay Beach'), findsNothing);
    // Their trip there is one tap away.
    expect(find.text('Seoul and Busan'), findsOneWidget);
    expect(find.text('New trip to Korea'), findsOneWidget);
    await _tap(tester, find.text('Food 1'));
    expect(find.text('Gwangjang Market'), findsOneWidget);
    expect(find.text('Hotel Skypark'), findsNothing);
    // The row goes, and the way back is still there.
    await _tap(tester, find.byTooltip('Remove Gwangjang Market from Saved'));
    expect(find.text('Gwangjang Market'), findsNothing);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('from Saved to the right day of the right trip', (tester) async {
    final planner = _Planner();
    await _open(
      tester,
      const SavedCountryScreen(country: 'Korea'),
      reels: _Reels(mine),
      planner: planner,
    );
    await _tap(tester, find.byTooltip('Add Haeundae Beach to a trip'));
    // The trip goes to Busan on day 3.
    await _tap(tester, find.text('Add to day 3'));
    expect(planner.added.single, containsPair('day', 3));
    expect(planner.added.single, containsPair('kind', 'Sight'));
    expect(planner.added.single, containsPair('source', 'search'));
  });

  testWidgets('a trip adds from Saved by kind, stays by the night', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(
      tester,
      const PlanScreen(id: 'p1', day: 1),
      reels: _Reels(mine),
      planner: planner,
    );
    await _tap(tester, find.bySemanticsLabel(RegExp('^Add')).last);
    await _tap(tester, find.text('Saved'));
    expect(find.text('From your saved'), findsOneWidget);
    expect(find.text('Saved in Seoul'), findsOneWidget);
    expect(find.text('More for this trip'), findsOneWidget);
    expect(find.text('Railay Beach'), findsNothing);

    await _tap(tester, find.text('Food 1'));
    expect(find.text('Hotel Skypark'), findsNothing);
    await _tap(tester, find.byTooltip('Add Gwangjang Market to day 1'));
    expect(planner.added.single, containsPair('kind', 'Food'));
    // Still open, and it shows what is done.
    expect(find.text('On day 1 of this trip'), findsOneWidget);

    await _tap(tester, find.text('Stays 1'));
    await _tap(tester, find.byTooltip('Add Hotel Skypark as my stay'));
    await _tap(tester, find.text('Add as my stay').last);
    expect(planner.added.last, containsPair('kind', 'Stay'));
    expect(planner.added.last['details'], {'nights': 2});

    await _tap(tester, find.text('All 4'));
    await _tap(tester, find.text('Show 1 saved in other places'));
    expect(find.text('Railay Beach'), findsOneWidget);
  });
}
