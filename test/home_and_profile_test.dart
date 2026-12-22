import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/account/account_settings_screen.dart';
import 'package:travelhues_mapp/features/account/edit_profile_screen.dart';
import 'package:travelhues_mapp/features/account/saved_screen.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/onboarding/waitlist_screen.dart';
import 'package:travelhues_mapp/features/planner/home_destinations.dart';
import 'package:travelhues_mapp/features/planner/home_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/planner_widgets.dart';
import 'package:travelhues_mapp/features/planner/traveler_tabs.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/models/people.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

Map<String, dynamic> _trip(String title, String mood, {String by = ''}) => {
  'id': title,
  'title': title,
  'country': 'Thailand',
  'places': ['Krabi'],
  'cover': 'krabi',
  'mood': mood,
  'days': 5,
  'price': 0,
  if (by.isNotEmpty) 'creator': {'id': by, 'displayName': by},
};

Map<String, dynamic> _place(String name, int perDay, {bool free = true}) => {
  'name': name,
  'cover': 'dunes',
  'sub': 'Two places',
  'budget': {
    'days': 8,
    'levels': [
      for (final (i, l) in ['Budget', 'Comfort', 'Luxury'].indexed)
        {'level': l, 'perDay': perDay * (i + 1), 'total': perDay * (i + 1) * 8},
    ],
  },
  if (free)
    'visaFree': {
      'label': 'No visa',
      'stay': 'Up to 30 days',
      'steps': ['Carry your passport.'],
      'sources': [
        {'label': 'Official page', 'url': 'https://immigration.gov.np'},
      ],
      'checkedOn': '2026-12-22',
    },
};

final _plan = {
  'id': 'p1',
  'title': 'Thailand',
  'destination': 'Thailand',
  'cover': 'bangkok',
  'places': ['Bangkok'],
  'dateRange': '6 to 8 Mar',
  'daysToGo': 20,
  'nights': 2,
  'travellers': 2,
  'bookings': {'total': 2, 'done': 0},
  'share': {'role': 'owner', 'people': []},
  'todo': [
    {'kind': 'Stay', 'place': 'Bangkok', 'day': 1, 'nights': 2},
  ],
  'days': [
    {'n': 1, 'place': 'Bangkok', 'label': 'Day 1', 'items': []},
  ],
  'checks': [
    {'key': 'tdac', 'title': 'Arrival card', 'sub': 'Free', 'done': false},
  ],
};

class _Planner extends PlannerRepository {
  _Planner({this.hasTrip = true}) : super(Dio());
  final bool hasTrip;
  final ticked = <String, bool>{};
  final added = <Map<String, dynamic>>[];

  @override
  Future<List<PlanSummary>> myPlans() async => [
    if (hasTrip) PlanSummary.fromJson(_plan),
  ];
  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson({
    ..._plan,
    'checks': [
      {
        ...((_plan['checks'] as List).single as Map).cast<String, dynamic>(),
        'done': ticked['tdac'] ?? false,
      },
    ],
  });
  @override
  Future<PlanView> setCheck(String id, String checkId, bool done) {
    ticked[checkId] = done;
    return plan(id);
  }

  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) {
    added.add(body);
    return plan(id);
  }

  @override
  Future<List<TripCard>> catalog(CatalogQuery q) async => [
    TripCard.fromJson(_trip('Slow Krabi', 'Beaches', by: 'Ploy')),
    TripCard.fromJson(_trip('Bangkok bites', 'Food')),
  ];
  @override
  Future<List<ThingToDo>> thingsToDo(String country) async => [
    ThingToDo.fromJson({
      'place': 'Bangkok',
      'title': 'Floating market morning trip',
      'bookAt': [
        {
          'partner': 'Klook',
          'note': 'n',
          'go': {'partner': 'klook'},
        },
      ],
    }),
  ];
  @override
  Future<List<DestinationPreset>> destinations() async => [
    DestinationPreset.fromJson(_place('Thailand', 8000)),
    DestinationPreset.fromJson(_place('Japan', 13500, free: false)),
    DestinationPreset.fromJson(_place('Nepal', 4000)),
  ];
}

class _NoAuth extends Fake implements AuthRepository {}

class _People extends PeopleRepository {
  _People() : super(Dio(), _NoAuth());
  final sent = <Map<String, dynamic>>[];
  @override
  Future<Person> updateMe(Map<String, dynamic> patch) async {
    sent.add(patch);
    return _asha;
  }

  @override
  Future<List<ContentMark>> loadMarks() async => const [];
}

const _asha = Person(
  username: 'asha',
  displayName: 'Asha Rao',
  headline: 'Slow trips',
  bio: '',
  avatarUrl: '',
  coverUrl: '',
  role: 'traveler',
  email: 'asha@example.test',
  country: 'IN',
  homeAirport: 'BLR',
  hobbies: ['Food'],
);

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    username: 'asha',
    displayName: 'Asha Rao',
  );
}

Future<List<String>> _open(
  WidgetTester tester,
  Widget child, {
  _Planner? planner,
  _People? people,
  Person me = _asha,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => child)],
    errorBuilder: (_, state) {
      went.add(Uri.decodeFull('${state.uri}').replaceAll('+', ' '));
      return const Scaffold(body: Text('elsewhere'));
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
        peopleRepositoryProvider.overrideWithValue(people ?? _People()),
        homeCreatorsProvider.overrideWith((ref) async => []),
        meProvider.overrideWith((ref) async => me),
        allCountriesProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  return went;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder at) async {
  await tester.scrollUntilVisible(
    at,
    260,
    scrollable: find.byType(Scrollable).first,
  );
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('home shows the real logo and what the trip still needs', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, const PlannerHomeScreen(), planner: planner);
    final logo = tester.widget<Image>(
      find.descendant(
        of: find.byType(HueWordmark),
        matching: find.byType(Image),
      ),
    );
    expect((logo.image as AssetImage).assetName, contains('travelhues-logo'));

    expect(find.text('2 things left'), findsOneWidget);
    expect(find.text('A stay in Bangkok'), findsOneWidget);
    await _scrollTo(tester, find.byTooltip('Mark done: Arrival card'));
    await tester.tap(find.byTooltip('Mark done: Arrival card'));
    await _settle(tester);
    expect(planner.ticked['tdac'], isTrue);
    expect(find.text('Arrival card'), findsNothing);
    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(planner.ticked['tdac'], isFalse);
  });

  testWidgets('home: a mood filters the trips; an activity joins the trip', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, const PlannerHomeScreen(), planner: planner);
    await _scrollTo(tester, find.text('Slow Krabi'));
    await tester.ensureVisible(find.text('Food'));
    await _settle(tester);
    await tester.tap(find.text('Food'));
    await _settle(tester);
    expect(find.text('Bangkok bites'), findsOneWidget);
    expect(find.text('Slow Krabi'), findsNothing);

    await _scrollTo(tester, find.text('Floating market morning trip'));
    await tester.tap(find.text('Floating market morning trip'));
    await _settle(tester);
    expect(find.text('Klook'), findsOneWidget);
    await tester.tap(find.text('Add to Thailand'));
    await _settle(tester);
    expect(planner.added.single, containsPair('kind', 'Activity'));
    expect(find.text('Added to day 1'), findsOneWidget);

    await _scrollTo(tester, find.text('Thank you'));
    await tester.tap(find.text('Thank you'));
    await _settle(tester);
    expect(find.text('khop-khun'), findsOneWidget);
  });

  testWidgets('home without a trip starts from a few words', (tester) async {
    final went = await _open(
      tester,
      const PlannerHomeScreen(),
      planner: _Planner(hasTrip: false),
    );
    await tester.enterText(find.byType(TextField), 'Krabi in March');
    await tester.tap(find.byTooltip('Plan this trip'));
    await _settle(tester);
    expect(went.last, '/trips/new?wish=Krabi in March');
  });

  testWidgets('profile shows settings with their values and saves in place', (
    tester,
  ) async {
    final people = _People();
    await _open(tester, const AccountScreen(), people: people);
    expect(find.text('Profile and settings'), findsOneWidget);
    expect(find.text('Asha Rao'), findsOneWidget);
    expect(find.text('Bengaluru'), findsOneWidget);
    expect(find.text('asha@example.test'), findsOneWidget);
    await tester.tap(find.text('Home airport'));
    await _settle(tester);
    await tester.tap(find.text('DEL'));
    await _settle(tester);
    expect(people.sent.single, {'homeAirport': 'DEL'});
    await tester.pump(const Duration(seconds: 4)); // The toast leaves.
    await _settle(tester);
    await _scrollTo(tester, find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await _settle(tester);
    expect(find.text('Sign out?'), findsOneWidget);
  });

  testWidgets('edit profile checks, then sends every field', (tester) async {
    final people = _People();
    await _open(tester, const EditProfileScreen(), people: people);
    final name = find.widgetWithText(TextField, 'Name');
    await _scrollTo(tester, name);
    await tester.enterText(name, '');
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(find.text('Add your name'), findsOneWidget);
    expect(people.sent, isEmpty);
    await tester.enterText(name, 'Asha R');
    await _scrollTo(tester, find.text('Bengaluru'));
    await tester.tap(find.text('Bengaluru'));
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(people.sent.single, {
      'displayName': 'Asha R',
      'headline': 'Slow trips',
      'country': 'IN',
      'homeAirport': '',
      'hobbies': ['Food'],
      'countriesTraveled': [],
    });
  });

  testWidgets('settings asks before leaving; saved starts empty', (
    tester,
  ) async {
    await _open(tester, const AccountSettingsScreen());
    expect(find.text('Current password'), findsOneWidget);
    await tester.tap(find.text('Change password').last);
    await _settle(tester);
    expect(find.text('Enter your current password'), findsOneWidget);
    await _scrollTo(tester, find.text('Delete account'));
    await tester.tap(find.text('Delete account'));
    await _settle(tester);
    expect(find.text('Delete account?'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, const SavedScreen());
    expect(find.text('No saved finds yet'), findsOneWidget);
    await tester.tap(find.text('Itineraries (0)'));
    await _settle(tester);
    expect(find.text('No saved itineraries yet'), findsOneWidget);
  });

  testWidgets('home: what a trip costs follows the comfort you pick', (
    tester,
  ) async {
    final went = await _open(tester, const PlannerHomeScreen());
    await _scrollTo(tester, find.text('What will it cost?'));
    await _scrollTo(tester, find.textContaining('Our rough guide'));
    // Creators' trips sit side by side.
    expect(
      find.ancestor(
        of: find.text('Slow Krabi', skipOffstage: false),
        matching: find.byType(HueRail, skipOffstage: false),
      ),
      findsWidgets,
    );
    expect(find.text('About \u20B91,28,000'), findsOneWidget);
    await tester.ensureVisible(find.text('Luxury'));
    await _settle(tester);
    await tester.tap(find.text('Luxury'));
    await _settle(tester);
    expect(find.text('About \u20B91,92,000'), findsOneWidget);
    await tester.tap(find.text('About \u20B91,92,000'));
    await _settle(tester);
    expect(went.last, '/trips/new?to=Thailand&budget=Luxury');
  });

  testWidgets('home: visa-free countries say what to carry and who says so', (
    tester,
  ) async {
    final went = await _open(tester, const PlannerHomeScreen());
    await _scrollTo(tester, find.text('Visa-free for Indians'));
    await _scrollTo(tester, find.text('Up to 30 days').first);
    final rail = find.byType(VisaFreeRail);
    expect(
      find.descendant(of: rail, matching: find.text('Japan')),
      findsNothing,
    );
    await tester.tap(
      find.descendant(of: rail, matching: find.text('Thailand')),
    );
    await _settle(tester);
    expect(find.text('Carry your passport.'), findsOneWidget);
    expect(find.text('Official page'), findsOneWidget);
    expect(find.textContaining('Checked on 22 Dec'), findsOneWidget);
    await tester.tap(find.text('Plan a trip to Thailand'));
    await _settle(tester);
    expect(went.last, '/trips/new?to=Thailand');
  });

  testWidgets('home: other passports are not told they are visa-free', (
    tester,
  ) async {
    await _open(
      tester,
      const PlannerHomeScreen(),
      me: const Person(
        username: 'asha',
        displayName: 'Asha Rao',
        headline: '',
        bio: '',
        avatarUrl: '',
        coverUrl: '',
        role: 'traveler',
        country: 'GB',
      ),
    );
    await _scrollTo(tester, find.textContaining('Our rough guide'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await _settle(tester);
    expect(find.text('Visa-free for Indians'), findsNothing);
  });
}
