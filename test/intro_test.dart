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
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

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
        '/login/user',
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
    expect(landingAfterLogin(SessionRole.traveler, '/plans'), '/plans');
    expect(landingAfterLogin(SessionRole.traveler, null), '/welcome?new=1');
    expect(landingAfterLogin(SessionRole.tcc, null), '/storefront');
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
            path: '/login/user',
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
      expect(find.text('Skip'), findsOneWidget);

      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
        expect(find.text(introSlides[i].title), findsOneWidget);
      }

      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('Look around first'), findsOneWidget);
      expect(find.text('I have an account'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('Skip leaves for Home and remembers the tour was seen', (
      tester,
    ) async {
      await pumpIntro(tester);
      await tester.tap(find.text('Skip'));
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

    testWidgets('Look around first goes straight to Home', (tester) async {
      await pumpIntro(tester);
      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
      }
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('after sign-in, Skip continues to where the person was going', (
      tester,
    ) async {
      await pumpIntro(tester, next: '/plans');
      await tester.tap(find.text('Skip'));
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
          GoRoute(
            path: '/welcome',
            builder: (_, _) => const TravelerWelcomeScreen(onlyNew: true),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_Asha.new),
            meProvider.overrideWith((_) async => _person(country)),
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

    testWidgets('four questions, then the first trip', (tester) async {
      final people = await pumpSetup(tester);
      expect(find.text('Hi Asha, what do you travel for?'), findsOneWidget);
      await tester.tap(find.text('Food'));
      await tester.tap(find.text('Beaches'));
      await tester.tap(find.text('Beaches'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Where have you been?'), findsOneWidget);
      await tester.tap(find.text('Thailand'));
      await tester.tap(find.text('Nepal'));
      await tester.pumpAndSettle();
      expect(find.text('2 countries so far'), findsOneWidget);
      await tester.tap(find.text('Nepal'));
      await tester.ensureVisible(find.text('Find another country'));
      await tester.tap(find.text('Find another country'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Peru'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Peru'), findsOneWidget);
      expect(find.text('2 countries so far'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Singapore'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // The phone's Back is one step back, not out.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Which passport do you hold?'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bengaluru'));
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(people.saved, {
        'hobbies': ['Food'],
        'countriesTraveled': ['TH', 'PE'],
        'homeAirport': 'BLR',
        'country': 'SG',
      });
      expect(find.text('You are all set, Asha'), findsOneWidget);
      await tester.tap(find.text('Plan my first trip'));
      await tester.pumpAndSettle();
      expect(find.text('new trip'), findsOneWidget);
    });

    testWidgets('someone we know goes straight to Home', (tester) async {
      await pumpSetup(tester, country: 'IN');
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('fits a small phone with very large text', (tester) async {
      await pumpSetup(tester, size: const Size(320, 568), textScale: 2);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Skip for now'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Plan my first trip'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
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
