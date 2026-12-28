import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/intro/intro_content.dart';
import 'package:travelhues_mapp/features/intro/intro_screen.dart';
import 'package:travelhues_mapp/features/intro/intro_store.dart';
import 'package:travelhues_mapp/features/onboarding/traveler_welcome_screen.dart';
import 'package:travelhues_mapp/features/onboarding/waitlist_screen.dart'
    show allCountriesProvider;
import 'package:travelhues_mapp/features/trips/share_intent.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';
import 'package:travelhues_mapp/shared/towns.dart';
import 'package:travelhues_mapp/shared/where.dart';

void main() {
  group('shouldShowIntro', () {
    test('greets a signed-out first-timer on Home', () {
      expect(shouldShowIntro(seen: false, signedIn: false, path: '/'), isTrue);
    });

    test('never after it has been seen, or while storage is still loading', () {
      expect(shouldShowIntro(seen: true, signedIn: false, path: '/'), isFalse);
      expect(shouldShowIntro(seen: null, signedIn: false, path: '/'), isFalse);
    });

    test('never for signed-in people', () {
      expect(shouldShowIntro(seen: false, signedIn: true, path: '/'), isFalse);
    });

    test('never interrupts deep links and sign-in', () {
      for (final path in [
        '/join/abc123',
        '/login',
        '/signup',
        '/u/aanya',
        '/stories/a/b',
        '/deals/1',
      ]) {
        expect(
          shouldShowIntro(seen: false, signedIn: false, path: path),
          isFalse,
          reason: path,
        );
      }
    });
  });

  group('introRouteAfterLogin', () {
    test('sends a login through the tour, then on to where it was going', () {
      expect(
        introRouteAfterLogin(
          seen: true,
          role: SessionRole.traveler,
          destination: '/plans/goa',
        ),
        IntroFlags.showAfterEveryLogin ? '/intro?next=%2Fplans%2Fgoa' : isNull,
      );
    });

    test('a first login always gets the tour', () {
      expect(
        introRouteAfterLogin(
          seen: false,
          role: SessionRole.traveler,
          destination: '/',
        ),
        '/intro?next=%2F',
      );
    });

    test('admins never do', () {
      expect(
        introRouteAfterLogin(
          seen: false,
          role: SessionRole.admin,
          destination: '/admin',
        ),
        isNull,
      );
    });
  });

  test('the app\'s own links are not shared bookings', () {
    expect(isOwnLink('travelhues://open/trips/join/AB12'), isTrue);
    expect(
      isOwnLink('io.supabase.travelhues://login-callback#access_token=x'),
      isTrue,
    );
    expect(isOwnLink('https://www.instagram.com/reel/abc'), isFalse);
    expect(isOwnLink('Booking HB-2041: 3 nights, check in 1 Apr'), isFalse);
  });

  test('a sign-in goes back where it came from, or on to the setup', () {
    String? traveler(String? back) =>
        landingAfterLogin(SessionRole.traveler, back);
    expect(traveler(null), '/welcome?new=1');
    expect(traveler('/'), '/welcome?new=1');
    // From any page: the questions first, then back to that page.
    final there = Uri.parse(traveler('/t/a1?day=2')!);
    expect(there.path, '/welcome');
    expect(there.queryParameters, {'new': '1', 'next': '/t/a1?day=2'});
    // A friend's trip or a booking they are keeping comes first.
    for (final now in ['/trips/join/AB12', '/trip-invite/x', '/trips/add']) {
      expect(traveler(now), now);
    }
    expect(landingAfterLogin(SessionRole.tcc, '/orders'), '/orders');
    expect(landingAfterLogin(SessionRole.tcc, null), '/storefront');
    // A creator lands on Home like everyone, without the first questions.
    expect(landingAfterLogin(SessionRole.traveler, null, creator: true), '/');
    expect(
      landingAfterLogin(SessionRole.traveler, '/creator/shop', creator: true),
      '/creator/shop',
    );
  });

  group('IntroScreen', () {
    late GoRouter router;

    Future<void> pumpIntro(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      double textScale = 1,
      String? next,
    }) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      router = GoRouter(
        initialLocation: '/intro',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/intro',
            builder: (_, _) => IntroScreen(next: next),
          ),
          GoRoute(
            path: '/plans',
            builder: (_, _) => const Scaffold(body: Text('plans')),
          ),
          GoRoute(
            path: '/signup',
            builder: (_, _) => const Scaffold(body: Text('signup')),
          ),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('login')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> next(WidgetTester tester) async {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }

    testWidgets('walks the slides and ends on the account actions', (
      tester,
    ) async {
      await pumpIntro(tester);
      expect(find.text(introSlides[0].title), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);

      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
        expect(find.text(introSlides[i].title), findsOneWidget);
      }

      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('Look around first'), findsNothing);
      expect(find.text('I have an account'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('Sign in leaves for the first page and remembers the tour was seen', (
      tester,
    ) async {
      await pumpIntro(tester);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('home'), findsOneWidget);
      expect(
        await const FlutterSecureStorage().read(key: 'th_intro_seen'),
        '1',
      );
    });

    testWidgets('Create account opens sign-up with Home behind it', (
      tester,
    ) async {
      await pumpIntro(tester);
      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
      }
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('signup'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('Sign in continues to where the person was going', (
      tester,
    ) async {
      await pumpIntro(tester, next: '/plans');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('plans'), findsOneWidget);
    });

    testWidgets('fits a small phone with very large text', (tester) async {
      await pumpIntro(tester, size: const Size(320, 568), textScale: 2);
      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('first setup', () {
    Future<_FakePeople> pumpSetup(
      WidgetTester tester, {
      String country = '',
      Person? me,
      bool onlyNew = true,
      String? next,
      Locator? phone,
      Size size = const Size(390, 844),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final people = _FakePeople();
      final router = GoRouter(
        initialLocation: '/welcome',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('home')),
          GoRoute(
            path: '/trips/new',
            builder: (_, _) => const Text('new trip'),
          ),
          GoRoute(path: '/t/a1', builder: (_, _) => const Text('the trip')),
          GoRoute(
            path: '/welcome',
            builder: (_, _) =>
                TravelerWelcomeScreen(onlyNew: onlyNew, next: next),
          ),
        ],
      );
      FlutterSecureStorage.setMockInitialValues({});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_Asha.new),
            meProvider.overrideWith((_) async => me ?? _person(country)),
            townsProvider.overrideWith((_) async => _towns),
            locatorProvider.overrideWithValue(phone ?? _Phone(null)),
            peopleRepositoryProvider.overrideWithValue(people),
            allCountriesProvider.overrideWith(
              (_) async => const [
                CountryItem(code: 'PE', name: 'Peru', flag: '🇵🇪'),
                CountryItem(code: 'TH', name: 'Thailand', flag: '🇹🇭'),
              ],
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return people;
    }

    Future<void> tap(WidgetTester tester, Finder at) async {
      await tester.ensureVisible(at);
      await tester.tap(at);
      await tester.pumpAndSettle();
    }

    testWidgets('four questions, then what to do first', (tester) async {
      final phone = _Phone(const Where(12.31, 76.65));
      final people = await pumpSetup(tester, phone: phone);
      expect(
        find.text('Hi Asha, which passport do you hold?'),
        findsOneWidget,
      );
      // Any passport, not only the three on the page.
      List<HueChip> tags() => tester.widgetList<HueChip>(find.byType(HueChip)).toList();
      expect([for (final t in tags()) t.label], ['🇮🇳  India', '🇳🇵  Nepal', '🇺🇸  United States']);
      expect([for (final t in tags()) t.selected], [true, false, false]);
      await tap(tester, find.text('Search your country'));
      await tap(tester, find.textContaining('Peru'));
      expect(find.text('Peru'), findsOneWidget);
      expect(find.text('Search your country'), findsNothing);
      expect([for (final t in tags()) t.selected], [false, false, false]);
      await tap(tester, find.text('Continue'));

      expect(find.text('Where do you live?'), findsOneWidget);
      expect(phone.asked, 0);
      await tap(tester, find.text('Use my location'));
      expect(phone.asked, 1);
      expect(find.text('Mysuru'), findsOneWidget);
      expect(find.text('MYQ'), findsOneWidget);
      await tap(tester, find.text('BLR'));
      await tap(tester, find.text('Continue'));

      await tap(tester, find.text('Food'));
      await tap(tester, find.text('Beaches'));
      await tap(tester, find.text('Beaches'));
      await tap(tester, find.text('Continue'));
      // The phone's Back is one step back, not out.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('What do you travel for?'), findsOneWidget);
      await tap(tester, find.text('Continue'));

      expect(find.text('Where have you been?'), findsOneWidget);
      await tap(tester, find.text('Thailand'));
      await tap(tester, find.text('Finish'));
      expect(people.saved, {
        'country': 'PE',
        'homeCity': 'Mysuru',
        'homeAirport': 'BLR',
        'hobbies': ['Food'],
        'countriesTraveled': ['TH'],
      });
      expect(find.text('You are all set, Asha'), findsOneWidget);
      expect(find.textContaining('Join a friend'), findsOneWidget);
      await tap(tester, find.text('Plan a trip with Niya'));
      expect(find.text('new trip'), findsOneWidget);
    });

    testWidgets('one of the three passports is one tap', (tester) async {
      final people = await pumpSetup(tester);
      await tap(tester, find.textContaining('Nepal'));
      await tap(tester, find.text('Continue'));
      for (var i = 0; i < 3; i++) {
        await tap(tester, find.text('Skip for now'));
      }
      expect(people.saved, {'country': 'NP'});
    });

    testWidgets('without location the city is typed', (tester) async {
      final people = await pumpSetup(tester, phone: _Phone(null));
      await tap(tester, find.text('Continue'));
      await tap(tester, find.text('Use my location'));
      expect(find.textContaining('Everything works without it'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'udu');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Udupi'));
      expect(find.text('IXE'), findsOneWidget);
      await tap(tester, find.text('Continue'));
      await tap(tester, find.text('Skip for now'));
      await tap(tester, find.text('Skip for now'));
      expect(people.saved, {
        'country': 'IN',
        'homeCity': 'Udupi',
        'homeAirport': 'IXE',
      });
    });

    testWidgets('skipping everything saves nothing, not a guess', (
      tester,
    ) async {
      final people = await pumpSetup(tester);
      for (var i = 0; i < 4; i++) {
        await tap(tester, find.text('Skip for now'));
      }
      expect(find.text('You are all set, Asha'), findsOneWidget);
      expect(people.saved, isNull);
    });

    testWidgets('goes back to the page they signed up from', (tester) async {
      await pumpSetup(tester, next: '/t/a1');
      for (var i = 0; i < 4; i++) {
        await tap(tester, find.text('Skip for now'));
      }
      expect(find.text('the trip'), findsOneWidget);
    });

    testWidgets('someone we know goes straight on', (tester) async {
      await pumpSetup(tester, country: 'IN');
      expect(find.text('home'), findsOneWidget);
      await pumpSetup(tester, country: 'IN', next: '/t/a1');
      expect(find.text('the trip'), findsOneWidget);
    });

    testWidgets('from the card on Home only what is missing is asked', (
      tester,
    ) async {
      await pumpSetup(tester, country: 'IN', onlyNew: false);
      expect(find.text('Hi Asha, where do you live?'), findsOneWidget);
    });

    testWidgets('fits a small phone with very large text', (tester) async {
      await pumpSetup(tester, size: const Size(320, 568), textScale: 2);
      await tap(tester, find.text('Skip for now'));
      await tester.enterText(find.byType(TextField), 'mysore');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Mysuru'));
      for (var i = 0; i < 3; i++) {
        await tap(tester, find.text('Skip for now'));
      }
      expect(find.text('Plan a trip with Niya'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

final _towns = Towns.parse(
  File('assets/towns/towns.json').readAsStringSync(),
);

/// Says yes and knows where it is, or says no.
class _Phone extends Locator {
  _Phone(this.where);
  final Where? where;
  var asked = 0;

  @override
  Future<bool> allowed() async => false;
  @override
  Future<WhereAnswer> ask() async {
    asked++;
    return where == null ? WhereAnswer.no : WhereAnswer.yes;
  }

  @override
  Future<Where?> at() async => where;
}

class _Asha extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    username: 'asha',
    displayName: 'Asha Rao',
  );
}

Person _person(String country) => Person(
  username: 'asha',
  displayName: 'Asha Rao',
  headline: '',
  bio: '',
  avatarUrl: '',
  coverUrl: '',
  role: 'traveler',
  country: country,
);

class _FakePeople extends Fake implements PeopleRepository {
  Map<String, dynamic>? saved;

  @override
  Future<Person> updateMe(Map<String, dynamic> patch) async {
    saved = patch;
    return _person('IN');
  }
}
