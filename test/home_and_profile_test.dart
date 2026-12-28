import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_kit.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/account/account_settings_screen.dart';
import 'package:travelhues_mapp/features/account/edit_profile_screen.dart';
import 'package:travelhues_mapp/features/account/how_it_works_screen.dart';
import 'package:travelhues_mapp/features/account/me_screen.dart';
import 'package:travelhues_mapp/features/auth/login_screens.dart';
import 'package:travelhues_mapp/features/auth/social_sign_in.dart';
import 'package:travelhues_mapp/features/creator/creator_account_screen.dart';
import 'package:travelhues_mapp/features/creators/creator_profile_screen.dart';
import 'package:travelhues_mapp/features/orders/orders_repository.dart';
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
import 'package:travelhues_mapp/shared/towns.dart';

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
  List<TravelerProfile> people = const [];
  List<TripCard> bought = const [];
  List<SeasonCard> reasons = const [];
  @override
  Future<List<SeasonCard>> seasons() async => reasons;
  @override
  Future<List<TravelerProfile>> travelers() async => people;
  @override
  Future<String> saveTraveler(TravelerProfile t) async {
    people = [t];
    return t.id;
  }

  @override
  Future<List<TripCard>> boughtTrips() async => bought;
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

class _Auth extends Fake implements AuthRepository {
  final opened = <SocialAccount>[];
  @override
  Future<void> signInWith(SocialAccount account) async {
    opened.add(account);
  }
}

class _People extends PeopleRepository {
  _People() : super(Dio(), _NoAuth());
  final sent = <Map<String, dynamic>>[];
  var deletes = 0;

  /// Like a server that will not delete yet: the dialog has to stay open.
  @override
  Future<void> deleteMe() async {
    deletes++;
    throw StateError('Not yet');
  }

  @override
  Future<Person> updateMe(Map<String, dynamic> patch) async {
    sent.add(patch);
    return _asha;
  }

  @override
  Future<List<ContentMark>> loadMarks() async => const [];
}

final _towns = Towns.parse(
  File('assets/towns/towns.json').readAsStringSync(),
);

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
  _SignedIn(this.role, this.creator);
  final SessionRole role;
  final bool creator;
  @override
  Future<Session?> build() async => Session(
    token: 't',
    refreshToken: 'r',
    role: role,
    username: 'asha',
    displayName: 'Asha Rao',
    creator: creator,
  );
}

extension on Person {
  Person get asCreator => const Person(
    username: 'asha',
    displayName: 'Asha Rao',
    headline: 'Slow trips',
    bio: '',
    avatarUrl: '',
    coverUrl: '',
    role: 'tcc',
    email: 'asha@example.test',
    country: 'IN',
    homeAirport: 'BLR',
    hobbies: ['Food'],
  );
}

Future<List<String>> _open(
  WidgetTester tester,
  Widget child, {
  _Planner? planner,
  _People? people,
  Person me = _asha,
  SessionRole role = SessionRole.traveler,
  bool creator = false,
  AuthRepository? auth,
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
        sessionProvider.overrideWith(() => _SignedIn(role, creator)),
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
        peopleRepositoryProvider.overrideWithValue(people ?? _People()),
        authRepositoryProvider.overrideWithValue(auth ?? _NoAuth()),
        socialAccountsProvider.overrideWith(
          (ref) async => {...SocialAccount.values},
        ),
        homeCreatorsProvider.overrideWith((ref) async => []),
        meProvider.overrideWith((ref) async => me),
        townsProvider.overrideWith((ref) async => _towns),
        allCountriesProvider.overrideWith(
          (ref) async => const [
            CountryItem(code: 'AF', name: 'Afghanistan'),
            CountryItem(code: 'IN', name: 'India'),
            CountryItem(code: 'NP', name: 'Nepal'),
          ],
        ),
        profileProvider.overrideWith((ref, username) async => me),
        creatorPageProvider.overrideWith(
          (ref, username) async => {
            'sections': ['trips'],
            'trips': [
              {
                'id': 't9',
                'title': 'Slow Krabi',
                'cover': 'krabi',
                'days': 5,
                'price': 0,
                'places': ['Krabi'],
              },
            ],
          },
        ),
        myOrdersProvider.overrideWith(
          () => OrderList(
            (_) async => [
              {'id': 'o1', 'kind': 'dm', 'status': 'paid', 'role': 'buyer'},
              {'id': 'o2', 'kind': 'dm', 'status': 'completed', 'role': 'buyer'},
            ],
          ),
        ),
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
    await _scrollTo(tester, find.text('Floating market morning trip'));
    await tester.tap(find.text('Floating market morning trip'));
    await _settle(tester);
    // On the card, and on the sheet over it.
    expect(find.text('Klook'), findsNWidgets(2));
    await tester.tap(find.text('Add to Thailand'));
    await _settle(tester);
    expect(planner.added.single, containsPair('kind', 'Activity'));
    expect(find.text('Added to day 1'), findsOneWidget);

    await _scrollTo(tester, find.text('Thank you'));
    await tester.tap(find.text('Thank you'));
    await _settle(tester);
    expect(find.text('khop-khun'), findsOneWidget);

    await _scrollTo(tester, find.text('Food'));
    await tester.ensureVisible(find.text('Food'));
    await _settle(tester);
    await tester.tap(find.text('Food'));
    await _settle(tester);
    expect(find.text('Bangkok bites'), findsOneWidget);
    expect(find.text('Slow Krabi'), findsNothing);
  });

  testWidgets('home: what they skipped, until it is put away', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    const me = Person(
      username: 'asha',
      displayName: 'Asha Rao',
      headline: '',
      bio: '',
      avatarUrl: '',
      coverUrl: '',
      role: 'traveler',
      hobbies: ['Food'],
    );
    final went = await _open(tester, const PlannerHomeScreen(), me: me);
    await _scrollTo(tester, find.text('Finish setting up'));
    expect(find.text('Still to add: your passport and home city.'), findsOneWidget);
    await tester.tap(find.byTooltip('Not now'));
    await _settle(tester);
    expect(find.text('Finish setting up'), findsNothing);
    expect(went, isEmpty);
    // It stays away, and nobody who told us everything sees it.
    await tester.pumpWidget(const SizedBox());
    await _open(tester, const PlannerHomeScreen(), me: me);
    expect(find.text('Finish setting up'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    FlutterSecureStorage.setMockInitialValues({});
    await _open(tester, const PlannerHomeScreen());
    expect(find.text('Finish setting up'), findsNothing);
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

  SeasonCard reason(String country, String title, String cover) =>
      SeasonCard.fromJson({
        'id': country,
        'country': country,
        'title': title,
        'when': 'Usually late March to early April',
        'cover': cover,
        'start': '2027-03-27',
        'end': '2027-04-03',
        'days': 8,
        'from': 58000,
      });
  final reasons = [
    reason('Japan', 'Plan your trip to Japan to see the cherry blossoms', 'sakura'),
    reason('Bhutan', 'Plan your trip to Bhutan for the masked dances of Paro', 'bhutan'),
  ];

  testWidgets('home without a trip: the line suggests what the picture shows', (
    tester,
  ) async {
    Future<List<String>> open() => _open(
      tester,
      const PlannerHomeScreen(),
      planner: _Planner(hasTrip: false)..reasons = reasons,
    );
    var went = await open();
    expect(find.textContaining('Where to next'), findsOneWidget);
    expect(find.text('Japan'), findsOneWidget);
    expect(find.text('To see the cherry blossoms'), findsOneWidget);
    expect(find.text('8 days in Japan'), findsOneWidget);
    await tester.fling(find.text('Japan'), const Offset(-300, 0), 1200);
    await _settle(tester);
    expect(find.text('8 days in Bhutan'), findsOneWidget);
    // Nothing typed: the arrow plans the trip in the picture.
    await tester.tap(find.byTooltip('Plan this trip'));
    await _settle(tester);
    expect(went.last, startsWith('/trips/new?to=Bhutan&from=2027-03-27'));

    // Typed words win over the picture.
    await tester.pumpWidget(const SizedBox());
    went = await open();
    await tester.enterText(find.byType(TextField), 'Hanoi for a weekend');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await _settle(tester);
    expect(went.last, '/trips/new?wish=Hanoi for a weekend');
  });

  testWidgets('home without a trip: the pictures change by themselves', (
    tester,
  ) async {
    Future<void> look() async {
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
    }

    Future<void> open() => _open(
      tester,
      const PlannerHomeScreen(),
      planner: _Planner(hasTrip: false)..reasons = reasons,
    );
    await open();
    expect(find.text('8 days in Japan'), findsOneWidget);
    await look();
    expect(find.text('8 days in Bhutan'), findsOneWidget);
    expect(find.text('Bhutan'), findsOneWidget);
    // After the last comes the first again, the same way on.
    await look();
    expect(find.text('8 days in Japan'), findsOneWidget);

    // Not from under a finger.
    final finger = await tester.startGesture(tester.getCenter(find.text('Japan')));
    await look();
    await look();
    expect(find.text('8 days in Japan'), findsOneWidget);
    await finger.cancel();
    await look();
    expect(find.text('8 days in Bhutan'), findsOneWidget);

    // Not while they type: the arrow would plan another trip.
    await tester.tap(find.byType(TextField));
    await look();
    await look();
    expect(find.text('8 days in Bhutan'), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await look();
    expect(find.text('8 days in Japan'), findsOneWidget);
  });

  testWidgets('home keeps its picture when the phone asks for less motion', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await _open(
      tester,
      const PlannerHomeScreen(),
      planner: _Planner(hasTrip: false)..reasons = reasons,
    );
    await tester.pump(const Duration(seconds: 12));
    await _settle(tester);
    expect(find.text('8 days in Japan'), findsOneWidget);
  });

  testWidgets('home fits a small phone with large letters', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final hasTrip in [false, true]) {
      await tester.pumpWidget(const SizedBox());
      await _open(
        tester,
        const PlannerHomeScreen(),
        planner: _Planner(hasTrip: hasTrip)..reasons = reasons,
      );
      tester.view.physicalSize = const Size(320, 640);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Japan'), hasTrip ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('home: the four ways on, with and without a trip', (
    tester,
  ) async {
    for (final (hasTrip, label, path) in [
      (false, 'Ready-made', '/discover?tab=Trips'),
      (false, 'Visa & entry', '/account/travelers'),
      (false, 'Saved', '/account/saved'),
      (false, 'Ask Niya', '/help'),
      (true, 'Bookings', '/trips/plan/p1?tab=bookings'),
      (true, 'Saved', '/account/saved'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      final went = await _open(
        tester,
        const PlannerHomeScreen(),
        planner: _Planner(hasTrip: hasTrip),
      );
      await _scrollTo(tester, find.text(label));
      await tester.tap(find.text(label));
      await _settle(tester);
      expect(went.last, path, reason: label);
    }
  });

  testWidgets('me: every row says what it holds and opens its own page', (
    tester,
  ) async {
    final planner = _Planner()
      ..bought = [
        TripCard.fromJson(_trip('Slow Krabi', 'Beaches', by: 'Ploy')),
      ];
    final went = await _open(tester, const MeScreen(), planner: planner);
    expect(find.text('Asha Rao'), findsOneWidget);
    expect(find.text('Add your passport expiry date'), findsOneWidget);
    expect(find.text('1 open'), findsOneWidget);
    for (final (row, path) in [
      ('Trips from creators', '/account/bought'),
      ('Calls and DMs', '/orders'),
      ('Saved', '/account/saved'),
      ('Travellers', '/account/travelers'),
      ('Asha Rao', '/account/edit'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      went.clear();
      final now = await _open(tester, const MeScreen(), planner: planner);
      await _scrollTo(tester, find.text(row));
      await tester.tap(find.text(row));
      await _settle(tester);
      expect(now.last, path);
    }
  });

  testWidgets('me: a home airport and a new passport are saved in place', (
    tester,
  ) async {
    final people = _People();
    final planner = _Planner()
      ..people = const [
        TravelerProfile(
          id: 't1',
          name: 'Asha',
          passportCountry: 'IN',
          passportExpiry: '2035-01-01',
          isMe: true,
        ),
      ];
    await _open(tester, const MeScreen(), people: people, planner: planner);
    expect(find.text('Add your passport expiry date'), findsNothing);
    await _scrollTo(tester, find.text('Home city'));
    // An account from before the city: it is read from the airport.
    expect(find.text('Bengaluru, BLR'), findsOneWidget);
    await tester.tap(find.text('Home city'));
    await _settle(tester);
    await tester.tap(find.text('Change'));
    await _settle(tester);
    expect(find.text('Save'), findsNothing);
    await tester.enterText(find.byType(TextField), 'gurgaon');
    await _settle(tester);
    await tester.tap(find.text('Gurugram'));
    await _settle(tester);
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(people.sent.single, {'homeCity': 'Gurugram', 'homeAirport': 'DEL'});

    await _scrollTo(tester, find.text('Passport'));
    expect(find.text('India'), findsOneWidget);
    await tester.tap(find.text('Passport'));
    await _settle(tester);
    // The current one is on top of the list.
    expect(
      tester.getTopLeft(find.widgetWithText(ListTile, 'India')).dy,
      lessThan(tester.getTopLeft(find.text('Afghanistan')).dy),
    );
    await tester.tap(find.text('Nepal'));
    await _settle(tester);
    expect(people.sent.last, {'country': 'NP'});
    // The travellers list has the same passport, without the old one's date.
    expect(planner.people.single.passportCountry, 'NP');
    expect(planner.people.single.passportExpiry, '');
  });

  testWidgets('a creator: profile, settings and public page', (tester) async {
    const maya = Person(
      username: 'asha',
      displayName: 'Asha Rao',
      headline: 'Slow trips by train',
      bio: 'I write slow travel guides for the hills.',
      avatarUrl: 'p1',
      coverUrl: 'krabi',
      role: 'tcc',
      email: 'asha@example.test',
      country: 'IN',
      hobbies: ['Food'],
      countriesTraveled: ['NP'],
      socials: [
        SocialLink(platform: 'instagram', url: 'instagram.com/asha'),
        SocialLink(platform: 'youtube', url: 'youtube.com/@asha'),
      ],
    );
    const tcc = SessionRole.tcc;
    final went = await _open(
      tester,
      const CreatorAccountScreen(),
      me: maya,
      role: tcc,
    );
    expect(find.text('Finish your page'), findsOneWidget);
    expect(find.textContaining('introduction video'), findsOneWidget);
    expect(find.text('Home airport'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await _settle(tester);
    expect(went.last, '/account');

    await tester.pumpWidget(const SizedBox());
    await _open(tester, const AccountScreen(), me: maya, role: tcc);
    expect(find.text('Password and account'), findsOneWidget);
    expect(find.text('Slow trips by train'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final from = await _open(
      tester,
      const CreatorProfileScreen(username: 'asha'),
      me: maya,
      role: tcc,
    );
    expect(find.text('Slow trips by train'), findsOneWidget);
    // The marks alone, with their names for a screen reader.
    expect(find.bySemanticsLabel('Instagram'), findsOneWidget);
    expect(find.bySemanticsLabel('YouTube'), findsOneWidget);
    expect(find.text('Instagram'), findsNothing);
    await _scrollTo(tester, find.text('Been to 1 country'));
    await tester.tap(find.text('Nepal'));
    await _settle(tester);
    expect(find.textContaining('No trip from here yet'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await _settle(tester);
    await _scrollTo(tester, find.text('Slow Krabi'));
    await tester.tap(find.text('Slow Krabi'));
    await _settle(tester);
    expect(from.last, '/t/t9');
  });

  testWidgets('one sign-in page for everyone, in the middle', (tester) async {
    final went = await _open(tester, const AuthFormScreen());
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('I am a creator'), findsNothing);
    expect(find.bySemanticsLabel('Back'), findsNothing);
    await _scrollTo(tester, find.textContaining('Ask us'));
    await tester.tap(find.textContaining('Ask us'));
    await _settle(tester);
    expect(went.last, '/join');
  });

  testWidgets('a creator goes to the other side and back', (tester) async {
    final went = await _open(
      tester,
      const MeScreen(),
      me: _asha.asCreator,
      creator: true,
    );
    final app = ProviderScope.containerOf(tester.element(find.byType(MeScreen)));
    await tester.tap(find.text('Switch to creator'));
    await _settle(tester);
    expect(went.last, '/storefront');
    expect(app.read(sessionProvider).value!.role, SessionRole.tcc);

    await tester.pumpWidget(const SizedBox());
    final back = await _open(
      tester,
      const CreatorAccountScreen(),
      me: _asha.asCreator,
      role: SessionRole.tcc,
    );
    final other = ProviderScope.containerOf(
      tester.element(find.byType(CreatorAccountScreen)),
    );
    await tester.tap(find.text('Switch to travelling'));
    await _settle(tester);
    expect(back, isNot(contains('/storefront')));
    expect(other.read(sessionProvider).value!.role, SessionRole.traveler);
    expect(other.read(sessionProvider).value!.isCreator, isTrue);

    // Their own travel answers are on the traveller side.
    await tester.pumpWidget(const SizedBox());
    await _open(tester, const MeScreen(), me: _asha.asCreator, creator: true);
    await _scrollTo(tester, find.text('Home city'));
    expect(find.text('Become a creator'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, const MeScreen());
    expect(find.text('Switch to creator'), findsNothing);
  });

  testWidgets('sign in says what is missing before it sends', (tester) async {
    await _open(
      tester,
      const AuthFormScreen(),
    );
    await tester.tap(find.text('Sign in').last);
    await _settle(tester);
    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('one tap to Google or Facebook, after saying yes to the terms', (
    tester,
  ) async {
    final auth = _Auth();
    await _open(
      tester,
      const AuthFormScreen(),
      auth: auth,
    );
    expect(find.textContaining('On Instagram?'), findsOneWidget);
    await tester.tap(find.text('Continue with Facebook'));
    await _settle(tester);
    expect(auth.opened, isEmpty);
    await tester.tap(find.text('Agree and continue'));
    await _settle(tester);
    expect(auth.opened, [SocialAccount.facebook]);
    // Said yes once: not asked again.
    await tester.tap(find.text('Continue with Google'));
    await _settle(tester);
    expect(auth.opened.last, SocialAccount.google);
  });

  testWidgets('how it works leads to a new trip', (tester) async {
    final went = await _open(tester, const HowItWorksScreen());
    await tester.tap(find.text('Plan a trip'));
    await _settle(tester);
    expect(went.last, '/trips/new');
  });

  testWidgets('settings: the account, and asking before signing out', (
    tester,
  ) async {
    await _open(tester, const AccountScreen());
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('asha@example.test'), findsNothing);
    await tester.tap(find.text('as***@example.test'));
    await _settle(tester);
    expect(find.text('asha@example.test'), findsOneWidget);
    expect(find.text('Home airport'), findsNothing);
    await _scrollTo(tester, find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await _settle(tester);
    expect(find.text('Sign out?'), findsOneWidget);
  });

  testWidgets('trips from creators: bought ones, or where to find some', (
    tester,
  ) async {
    await _open(tester, const BoughtTripsScreen());
    expect(find.text('None yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    final went = await _open(
      tester,
      const BoughtTripsScreen(),
      planner: _Planner()
        ..bought = [
          TripCard.fromJson(_trip('Slow Krabi', 'Beaches', by: 'Ploy')),
        ],
    );
    await tester.tap(find.text('Slow Krabi'));
    await _settle(tester);
    expect(went.last, '/t/Slow Krabi');
  });

  testWidgets(
    'edit profile: clears what you wrote, and never loses it unasked',
    (tester) async {
      final people = _People();
      const me = Person(
        username: 'asha',
        displayName: 'Asha Rao',
        headline: '',
        bio: 'I like slow trains and long lunches.',
        avatarUrl: 'p1',
        coverUrl: '',
        role: 'traveler',
        country: 'IN',
      );
      await _open(tester, const EditProfileScreen(), people: people, me: me);
      // Nothing changed yet, so there is nothing to save.
      expect(find.text('Save changes'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Change your photo'));
      await _settle(tester);
      await tester.tap(find.text('Remove photo'));
      await _settle(tester);
      expect(find.text('Remove photo'), findsNothing);
      expect(find.text('Save changes'), findsOneWidget);
      final bio = find.widgetWithText(TextField, 'About you');
      await _scrollTo(tester, bio);
      await tester.enterText(bio, '');
      await tester.tap(find.bySemanticsLabel('Back'));
      await _settle(tester);
      expect(find.text('Leave without saving?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await _settle(tester);
      await tester.tap(find.text('Save changes'));
      await _settle(tester);
      expect(people.sent.single, containsPair('bio', ''));
      expect(people.sent.single, containsPair('avatarDataUrl', ''));
    },
  );

  testWidgets('edit profile checks, then sends every field', (tester) async {
    final people = _People();
    await _open(tester, const EditProfileScreen(), people: people);
    final name = find.widgetWithText(TextField, 'Name');
    await _scrollTo(tester, name);
    await tester.enterText(name, '');
    await _settle(tester);
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(find.text('Add your name'), findsOneWidget);
    expect(people.sent, isEmpty);
    await tester.enterText(name, 'Asha R');
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(people.sent.single, {
      'displayName': 'Asha R',
      'headline': 'Slow trips',
      'countriesTraveled': [],
    });
  });

  testWidgets('edit profile for a creator: links by name, one of each', (
    tester,
  ) async {
    final people = _People();
    const me = Person(
      username: 'asha',
      displayName: 'Asha Rao',
      headline: 'Slow trains',
      bio: 'I plan slow train trips across Japan and Thailand.',
      avatarUrl: '',
      coverUrl: '',
      role: 'tcc',
      country: 'IN',
      socials: [SocialLink(platform: 'instagram', url: 'https://instagram.com/asha')],
    );
    await _open(tester, const EditProfileScreen(), people: people, me: me);
    await _scrollTo(tester, find.text('Add a link'));
    expect(find.widgetWithText(TextField, 'Instagram'), findsOneWidget);
    await tester.tap(find.text('Add a link'));
    await _settle(tester);
    expect(find.widgetWithText(HueRow, 'Instagram'), findsNothing);
    await tester.tap(find.widgetWithText(HueRow, 'Website'));
    await _settle(tester);
    final site = find.widgetWithText(TextField, 'Website');
    await tester.enterText(site, 'asha');
    await _settle(tester);
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(find.text('This link does not look right'), findsOneWidget);
    expect(people.sent, isEmpty);
    await tester.enterText(site, 'asha.example');
    await _settle(tester);
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(people.sent.single['socials'], [
      {'platform': 'instagram', 'url': 'https://instagram.com/asha'},
      {'platform': 'website', 'url': 'https://asha.example'},
    ]);
  });

  testWidgets('settings asks before leaving', (tester) async {
    final people = _People();
    await _open(tester, const AccountSettingsScreen(), people: people);
    expect(find.text('Current password'), findsOneWidget);
    await tester.tap(find.text('Change password').last);
    await _settle(tester);
    expect(find.text('Enter your current password'), findsOneWidget);
    await _scrollTo(tester, find.text('Delete account'));
    await tester.tap(find.text('Delete account'));
    await _settle(tester);
    expect(find.text('Delete account?'), findsOneWidget);
    expect(find.textContaining('Trips you own also disappear'), findsOneWidget);
    final confirm = find.widgetWithText(FilledButton, 'Delete account');
    await tester.tap(confirm);
    await _settle(tester);
    expect(people.deletes, 0, reason: 'nothing happens before DELETE is typed');
    await tester.enterText(
      find.widgetWithText(TextField, 'Type DELETE to confirm'),
      'delete',
    );
    await _settle(tester);
    await tester.tap(confirm);
    await _settle(tester);
    expect(people.deletes, 1);
    expect(find.text('Delete account?'), findsOneWidget);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
  });

  testWidgets('home: nothing to do in a country nobody is going to', (
    tester,
  ) async {
    await _open(
      tester,
      const PlannerHomeScreen(),
      planner: _Planner(hasTrip: false),
    );
    await _scrollTo(tester, find.text('What will it cost?'));
    expect(find.textContaining('Things to do', skipOffstage: false), findsNothing);
    expect(find.text('Thank you', skipOffstage: false), findsNothing);
  });

  testWidgets('home: what a trip costs follows the comfort you pick', (
    tester,
  ) async {
    final went = await _open(tester, const PlannerHomeScreen(), planner: _Planner(hasTrip: false));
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
