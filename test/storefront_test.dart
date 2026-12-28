import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/creators/creator_profile_screen.dart';
import 'package:travelhues_mapp/features/onboarding/waitlist_screen.dart';
import 'package:travelhues_mapp/features/orders/orders_repository.dart';
import 'package:travelhues_mapp/features/places/place_page_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/saved_trips.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

const _nila = Person(
  username: 'nila',
  displayName: 'Nila Rao',
  headline: 'Slow trips by train and boat',
  bio: 'I plan easy weeks for people who like to eat first and walk it off.',
  avatarUrl: 'p1',
  coverUrl: 'lagoon',
  role: 'tcc',
  country: 'IN',
  hobbies: ['Food', 'Hiking', 'Cities', 'Boats', 'Old bookshops'],
  countriesTraveled: ['NP', 'JP', 'TR', 'TH', 'VN', 'GE'],
  socials: [
    SocialLink(platform: 'instagram', url: 'instagram.com/nila'),
    SocialLink(platform: 'youtube', url: 'youtube.com/@nila'),
  ],
);

const _new = Person(
  username: 'nila',
  displayName: 'Nila Rao',
  headline: '',
  bio: '',
  avatarUrl: '',
  coverUrl: '',
  role: 'tcc',
  country: 'IN',
);

Map<String, dynamic> _trip(
  String id,
  String title,
  String country,
  String cover, {
  double price = 0,
}) => {
  'id': id,
  'title': title,
  'country': country,
  'homeCountry': country,
  'cover': cover,
  'days': 7,
  'price': price,
  'places': ['Old town', 'Hills'],
  'creator': {'username': 'nila', 'displayName': 'Nila Rao'},
};

final _trips = [
  _trip('t1', 'Krabi and Koh Lanta, no rush', 'Thailand', 'krabi'),
  _trip('t2', 'Tokyo and Kyoto, first time', 'Japan', 'japan', price: 499),
  _trip('t3', 'Istanbul and Cappadocia, slowly', 'Turkey', 'dunes'),
  _trip('t4', 'Hanoi streets, Hoi An lanterns', 'Vietnam', 'lanterns'),
  _trip('t5', 'Bangkok food in three nights', 'Thailand', 'bangkok'),
];

class _Auth extends Fake implements AuthRepository {}

class _People extends PeopleRepository {
  _People() : super(Dio(), _Auth());
  final sent = <Map<String, dynamic>>[];
  @override
  Future<Person> updateMe(Map<String, dynamic> patch) async {
    sent.add(patch);
    return _new;
  }
}

class _SignedIn extends SessionController {
  _SignedIn(this.role, this.username);
  final SessionRole role;
  final String username;
  @override
  Future<Session?> build() async => Session(
    token: 't',
    refreshToken: 'r',
    role: role,
    username: username,
    displayName: 'Someone',
  );
}

class _NoneSaved extends SavedTrips {
  @override
  Future<List<TripCard>> build() async => const [];
}

Future<List<String>> _open(
  WidgetTester tester, {
  Person person = _nila,
  bool own = false,
  _People? people,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) =>
            CreatorProfileScreen(username: 'nila', embedded: own),
      ),
    ],
    errorBuilder: (_, state) {
      went.add(Uri.decodeFull('${state.uri}').replaceAll('+', ' '));
      return const Scaffold(body: Text('elsewhere'));
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(
          () => _SignedIn(
            own ? SessionRole.tcc : SessionRole.traveler,
            own ? 'nila' : 'asha',
          ),
        ),
        peopleRepositoryProvider.overrideWithValue(people ?? _People()),
        meProvider.overrideWith((ref) async => person),
        savedTripsProvider.overrideWith(_NoneSaved.new),
        guideCountriesProvider.overrideWith((ref) async => {'Japan': 'japan'}),
        allCountriesProvider.overrideWith(
          (ref) async => const [
            CountryItem(code: 'GE', name: 'Georgia', flag: '🇬🇪'),
            CountryItem(code: 'IN', name: 'India', flag: '🇮🇳'),
            CountryItem(code: 'JP', name: 'Japan', flag: '🇯🇵'),
            CountryItem(code: 'NP', name: 'Nepal', flag: '🇳🇵'),
            CountryItem(code: 'TH', name: 'Thailand', flag: '🇹🇭'),
            CountryItem(code: 'TR', name: 'Türkiye', flag: '🇹🇷'),
            CountryItem(code: 'VN', name: 'Vietnam', flag: '🇻🇳'),
          ],
        ),
        profileProvider.overrideWith((ref, username) async => person),
        creatorPageProvider.overrideWith(
          (ref, username) async => {
            'sections': ['feat', 'trips', 'help', 'group', 'gear', 'reels'],
            'trips': _trips,
            'featured': _trips.first,
            'services': [
              {
                'kind': 'dm',
                'priceInr': 99,
                'slaHours': 24,
                'enabled': true,
              },
            ],
            'paymentsOpen': true,
          },
        ),
      ],
      child: MaterialApp.router(
        theme: ThemeData(brightness: Hue.dark ? Brightness.dark : null),
        routerConfig: router,
      ),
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
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => Hue.dark = false);

  testWidgets('who they are: from where, how they explore, where they went', (
    tester,
  ) async {
    final went = await _open(tester);
    expect(find.text('Nila Rao'), findsOneWidget);
    expect(find.textContaining('From India'), findsOneWidget);
    expect(find.text('How Nila explores'), findsOneWidget);
    // Their own words too.
    for (final like in _nila.hobbies) {
      expect(find.text(like), findsOneWidget);
    }
    await _scrollTo(tester, find.text('Been to 6 countries'));
    // Countries with a trip come first, also under another name.
    double at(String name) => tester
        .getTopLeft(find.text(name, skipOffstage: false).first)
        .dx;
    expect(at('Japan'), lessThan(at('Türkiye')));
    expect(at('Türkiye'), lessThan(at('Thailand')));
    expect(find.text('2 trips', skipOffstage: false), findsOneWidget);

    await tester.tap(find.text('Japan').first);
    await _settle(tester);
    expect(find.text('Nila’s trip there'), findsOneWidget);
    expect(find.text('About Japan'), findsOneWidget);
    await tester.tap(find.text('Plan a trip to Japan'));
    await _settle(tester);
    expect(went.last, '/trips/new?to=Japan');
  });

  testWidgets('trips lie side by side, and all of them in one list', (
    tester,
  ) async {
    final went = await _open(tester);
    await _scrollTo(tester, find.text('Start here'));
    expect(find.text('Krabi and Koh Lanta, no rush'), findsOneWidget);
    await _scrollTo(tester, find.text('Tokyo and Kyoto, first time'));
    final japan = tester.getRect(find.text('Tokyo and Kyoto, first time'));
    final istanbul = tester.getRect(
      find.text('Istanbul and Cappadocia, slowly', skipOffstage: false),
    );
    expect(istanbul.top, japan.top);
    expect(istanbul.left, greaterThan(japan.right));
    await tester.tap(find.text('See all 4'));
    await _settle(tester);
    await tester.tap(find.text('Hanoi streets, Hoi An lanterns').last);
    await _settle(tester);
    expect(went.last, '/t/t4');
  });

  testWidgets('a visitor sees no empty parts; its creator can fill them', (
    tester,
  ) async {
    await _open(tester, person: _new);
    expect(find.textContaining('Been to'), findsNothing);
    expect(find.textContaining('explore'), findsNothing);
    expect(find.text('Show where you have been'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final people = _People();
    await _open(tester, person: _new, own: true, people: people);
    await tester.tap(find.text('Add how you explore'));
    await _settle(tester);
    await tester.tap(find.text('Cities'));
    await _settle(tester);
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(people.sent.last, {
      'hobbies': ['Cities'],
    });
    // The countries of their trips are ticked, for them to confirm.
    await _scrollTo(tester, find.text('Show where you have been'));
    await tester.tap(find.text('Show where you have been'));
    await _settle(tester);
    await tester.tap(find.textContaining('Done'));
    await _settle(tester);
    expect(
      (people.sent.last['countriesTraveled'] as List).toSet(),
      {'JP', 'TH', 'TR', 'VN'},
    );
  });

  testWidgets('it fits a small phone with large letters, light and dark', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final dark in [false, true]) {
      Hue.dark = dark;
      await tester.pumpWidget(const SizedBox());
      await _open(tester, size: const Size(320, 640));
      await _scrollTo(tester, find.text('Been to 6 countries'));
      await _scrollTo(tester, find.text('Start here'));
      await _scrollTo(tester, find.text('Trips by Nila'));
      expect(tester.takeException(), isNull);
    }
  });
}
