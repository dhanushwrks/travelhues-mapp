import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/saved_screen.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/planner/plan_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/planner_widgets.dart';
import 'package:travelhues_mapp/features/reels/places_waiting.dart';
import 'package:travelhues_mapp/features/reels/reel_screen.dart';
import 'package:travelhues_mapp/features/reels/reels_repository.dart';
import 'package:travelhues_mapp/shared/models/people.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

Map<String, dynamic> _place(
  String id,
  String name,
  String city,
  String country, {
  String reel = '',
}) => {
  'id': id,
  'googlePlaceId': 'g$id',
  'name': name,
  'category': 'sightseeing',
  'lat': 1.0,
  'lng': 1.0,
  'city': city,
  'countryName': country,
  'savedReelId': reel,
};

Map<String, dynamic> _reel(
  String id,
  String destination,
  String country, {
  String status = 'review',
}) => {
  'id': id,
  'status': status,
  'url': 'https://www.instagram.com/reel/$id/',
  'platform': 'instagram',
  'authorHandle': 'ploy',
  'destination': destination,
  'countryName': country,
  'progress': {'stage': 'Reading the reel', 'percent': 40},
  'found': 3,
  'kept': 0,
};

Map<String, dynamic> _trip(
  String id,
  String title,
  String country,
  String home,
) => {
  'id': id,
  'slug': id,
  'title': title,
  'country': country,
  'homeCountry': home,
  'places': [country],
  'cover': 'tea',
  'mood': 'Slow',
  'days': 5,
  'price': 0,
  'status': 'live',
};

Map<String, dynamic> _plan(String id, String country, {String home = ''}) => {
  'id': id,
  'title': 'Our $country',
  'destination': country,
  'countries': [country],
  'homeCountries': [if (home.isNotEmpty) home else country],
  'cover': 'tea',
  'places': [country],
  'dateRange': '6 to 8 Mar',
  'daysToGo': 20,
  'nights': 2,
  'travellers': 2,
  'share': {'role': 'owner', 'people': []},
  'days': [
    for (final n in [1, 2])
      {'n': n, 'place': country, 'label': 'Day $n', 'items': []},
  ],
};

class _Reels extends ReelsRepository {
  _Reels({this.reels = const [], this.kept = const []}) : super(Dio());
  final List<Map<String, dynamic>> reels;
  final List<Map<String, dynamic>> kept;
  @override
  Future<List<Reel>> mine() async => [for (final r in reels) Reel.fromJson(r)];
  @override
  Future<List<KeptPlace>> places() async => [
    for (final k in kept) KeptPlace.fromJson(k),
  ];
}

class _Planner extends PlannerRepository {
  _Planner({this.plans = const [], List<Map<String, dynamic>>? saved})
    : saved = saved ?? [],
      super(Dio());
  final List<Map<String, dynamic>> plans;
  final List<Map<String, dynamic>> saved;
  final asked = <String>[];
  final added = <(String, Map<String, dynamic>)>[];
  bool offline = false;

  @override
  Future<List<TripCard>> savedTrips() async => [
    for (final t in saved) TripCard.fromJson(t),
  ];
  @override
  Future<void> saveTrip(String id) async {
    if (offline) throw Exception('offline');
    asked.add('save $id');
  }

  @override
  Future<void> unsaveTrip(String id) async => asked.add('drop $id');
  @override
  Future<List<PlanSummary>> myPlans() async => [
    for (final p in plans) PlanSummary.fromJson(p),
  ];
  @override
  Future<PlanView> plan(String id) async =>
      PlanView.fromJson(plans.firstWhere((p) => p['id'] == id));
  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) {
    added.add((id, body));
    return plan(id);
  }
}

class _NoAuth extends Fake implements AuthRepository {}

class _People extends PeopleRepository {
  _People([this.marks = const []]) : super(Dio(), _NoAuth());
  final List<ContentMark> marks;
  @override
  Future<List<ContentMark>> loadMarks() async => marks;
}

class _Session extends SessionController {
  _Session(this.on);
  final bool on;
  @override
  Future<Session?> build() async => on
      ? const Session(
          token: 't',
          refreshToken: 'r',
          role: SessionRole.traveler,
          username: 'asha',
          displayName: 'Asha Rao',
        )
      : null;
}

late ProviderContainer _box;

Future<List<String>> _open(
  WidgetTester tester,
  Widget child, {
  _Reels? reels,
  _Planner? planner,
  List<ContentMark> marks = const [],
  bool signedIn = true,
  PlacesWaiting? waiting,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => child)],
    errorBuilder: (_, state) {
      went.add('${state.uri}');
      return const Scaffold(body: Text('elsewhere'));
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(() => _Session(signedIn)),
        reelsRepositoryProvider.overrideWithValue(reels ?? _Reels()),
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
        peopleRepositoryProvider.overrideWithValue(_People(marks)),
        if (waiting != null) placesWaitingProvider.overrideWithValue(waiting),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  _box = ProviderScope.containerOf(tester.element(find.byType(Navigator).last));
  return went;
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

final _some = _Reels(
  reels: [
    _reel('r1', 'Krabi', 'Thailand'),
    _reel('r2', 'Bangkok', 'Thailand'),
    _reel('r3', 'Tbilisi', 'Georgia'),
    _reel('r4', '', '', status: 'processing'),
  ],
  kept: [
    _place('1', 'Railay Beach', 'Krabi', 'Thailand', reel: 'r1'),
    _place('2', 'Munnar tea hills', 'Munnar', 'India'),
  ],
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('groups all that is saved by country, the fullest first', () {
    final all = SavedByCountry.of(
      places: [for (final k in _some.kept) KeptPlace.fromJson(k)],
      reels: [for (final r in _some.reels) Reel.fromJson(r)],
      trips: [TripCard.fromJson(_trip('t1', 'Tea hills', 'Kerala', 'India'))],
      marks: [
        ContentMark.fromJson(const {
          'action': 'save',
          'kind': 'itinerary',
          'storySlug': 's',
          'title': 'A story',
          'homeCountry': 'india',
        }),
      ],
    );
    expect(all.countries.map((c) => '${c.country}: ${c.counts}'), [
      'India: 1 place, 2 itineraries',
      'Thailand: 1 place, 2 reels',
      'Georgia: 1 reel',
    ]);
    expect(all.unsorted.single.id, 'r4');
    expect(all.of('THAILAND')!.reels, hasLength(2));
  });

  testWidgets('Saved shows a square card for each country', (tester) async {
    final went = await _open(
      tester,
      const SavedScreen(),
      reels: _some,
      planner: _Planner(saved: [_trip('t1', 'Tea hills', 'Kerala', 'India')]),
    );
    expect(find.text('Finding the places'), findsOneWidget);
    final card = find.ancestor(
      of: find.text('Thailand'),
      matching: find.byType(AspectRatio),
    );
    await tester.ensureVisible(card);
    final size = tester.getSize(card);
    expect(size.width, size.height);
    expect(find.text('1 place, 1 itinerary'), findsOneWidget);
    await _tap(tester, find.text('Thailand'));
    expect(went.last, '/account/saved/in?country=Thailand');
  });

  testWidgets('a country without a trip offers a new one', (tester) async {
    final planner = _Planner(
      plans: [_plan('p1', 'Japan')],
      saved: [_trip('t1', 'Tea hills', 'Kerala', 'India')],
    );
    final went = await _open(
      tester,
      const SavedCountryScreen(country: 'India'),
      reels: _some,
      planner: planner,
    );
    expect(find.text('No trip to India yet'), findsOneWidget);
    expect(find.text('Our Japan'), findsNothing);
    await _tap(tester, find.text('Itineraries (1)'));
    expect(find.text('Tea hills'), findsOneWidget);
    await _tap(tester, find.text('Plan a trip to India'));
    expect(went.last, '/trips/new?to=India');
  });

  testWidgets('a trip to a part of the country counts', (tester) async {
    final went = await _open(
      tester,
      const SavedCountryScreen(country: 'India'),
      reels: _some,
      planner: _Planner(plans: [_plan('p1', 'Kerala', home: 'India')]),
    );
    expect(find.text('No trip to India yet'), findsNothing);
    await _tap(tester, find.text('Our Kerala'));
    expect(went.last, '/trips/plan/p1');
  });

  testWidgets('a reel goes on a trip to its country', (tester) async {
    final planner = _Planner(
      plans: [_plan('jp', 'Japan'), _plan('th', 'Thailand')],
    );
    await _open(
      tester,
      const SavedCountryScreen(country: 'Thailand'),
      reels: _some,
      planner: planner,
    );
    await _tap(tester, find.text('Reels (2)'));
    await _tap(tester, find.byTooltip('Add this reel to a trip').first);
    expect(find.text('Our Japan'), findsNothing);
    expect(find.text('Show my other trip'), findsOneWidget);
    expect(find.text('New trip to Thailand instead'), findsOneWidget);
    await _tap(tester, find.text('Add to day 1'));
    expect(planner.added.single.$1, 'th');
  });

  testWidgets('a reel whose places are not picked yet opens itself', (
    tester,
  ) async {
    final went = await _open(
      tester,
      const SavedCountryScreen(country: 'Georgia'),
      reels: _some,
    );
    await _tap(tester, find.byTooltip('Add this reel to a trip'));
    expect(went.last, '/account/reels/r3');
  });

  testWidgets('no trip there: plan one, and the places are offered on it', (
    tester,
  ) async {
    final planner = _Planner(plans: [_plan('jp', 'Japan')]);
    final went = await _open(
      tester,
      const SavedCountryScreen(country: 'Thailand'),
      reels: _some,
      planner: planner,
    );
    await _tap(tester, find.byTooltip('Add Railay Beach to a trip'));
    expect(find.textContaining('You have no trip to Thailand yet'), findsOne);
    await _tap(tester, find.text('Show my other trip'));
    expect(find.text('Add to day 1'), findsOneWidget);
    await _tap(tester, find.text('New trip to Thailand instead'));
    expect(went.last, '/trips/new?to=Thailand');

    // The planner tells of the new trip, and its page picks the places up.
    final waiting = _box.read(placesWaitingProvider);
    waiting.made(PlanSummary.fromJson(_plan('th', 'Thailand')));
    final next = _Planner(plans: [_plan('th', 'Thailand')]);
    await tester.pumpWidget(const SizedBox());
    await _open(
      tester,
      const PlanScreen(id: 'th'),
      planner: next,
      waiting: waiting,
    );
    await _tap(tester, find.text('Add to day 1'));
    expect(next.added.single.$2['title'], 'Railay Beach');
    expect(waiting.takeFor('th'), isNull);
  });

  test('a trip to another country does not get the places', () {
    final waiting = PlacesWaiting()
      ..keep(country: 'Thailand', places: const <TripPlace>[])
      ..made(PlanSummary.fromJson(_plan('jp', 'Japan')));
    expect(waiting.takeFor('jp'), isNull);
    waiting.made(PlanSummary.fromJson(_plan('th', 'Thailand')));
    expect(waiting.takeFor('th'), isNull);
  });

  final card = Scaffold(
    body: TripListCard(
      trip: TripCard.fromJson(_trip('t1', 'Tea hills', 'Kerala', 'India')),
      onTap: () {},
    ),
  );

  testWidgets('the heart on a trip saves it and can be undone', (tester) async {
    final planner = _Planner();
    await _open(tester, card, planner: planner);
    await _tap(tester, find.byTooltip('Save Tea hills'));
    expect(find.text('Itinerary saved for later'), findsOneWidget);
    await _tap(tester, find.byTooltip('Remove Tea hills from Saved'));
    await _tap(tester, find.text('Undo'));
    expect(planner.asked, ['save t1', 'drop t1', 'save t1']);
    expect(find.byTooltip('Remove Tea hills from Saved'), findsOneWidget);
  });

  testWidgets('a trip that could not be saved has an empty heart', (
    tester,
  ) async {
    await _open(tester, card, planner: _Planner()..offline = true);
    await _tap(tester, find.byTooltip('Save Tea hills'));
    expect(find.byTooltip('Save Tea hills'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('signed out, the heart goes to the sign-in', (tester) async {
    final went = await _open(tester, card, signedIn: false);
    await _tap(tester, find.byTooltip('Save Tea hills'));
    expect(went.last, startsWith('/login/user'));
  });
}
