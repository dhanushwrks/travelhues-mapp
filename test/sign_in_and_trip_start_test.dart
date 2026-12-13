import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/features/auth/login_screens.dart';
import 'package:travelhues_mapp/features/auth/test_logins.dart';
import 'package:travelhues_mapp/features/trips/trip_destination.dart';
import 'package:travelhues_mapp/shared/models/person.dart';

void main() {
  group('configuredTestAccounts', () {
    test('none unless both email and password are set', () {
      expect(configuredTestAccounts(), isEmpty);
      expect(
        configuredTestAccounts(travelerEmail: 'a@b.co', creatorPassword: 'x'),
        isEmpty,
      );
    });

    test('traveler and creator accounts sign in with their own intent', () {
      final accounts = configuredTestAccounts(
        travelerEmail: ' t@b.co ',
        travelerPassword: 'one',
        creatorEmail: 'c@b.co',
        creatorPassword: 'two',
      );
      expect(accounts.map((a) => a.intent), ['traveler', 'tcc']);
      expect(accounts.first.email, 't@b.co');
    });
  });

  group('trip destination', () {
    const countries = [
      CountryItem(code: 'ID', name: 'Indonesia'),
      CountryItem(code: 'TH', name: 'Thailand'),
    ];

    test('finds a country by code or by name', () {
      expect(findCountry('id', countries)?.name, 'Indonesia');
      expect(findCountry('Indonesia', countries)?.code, 'ID');
      expect(findCountry('Japan', countries), isNull);
      expect(findCountry('', countries), isNull);
    });

    test('asks where in the country once it is known', () {
      expect(whereQuestion('Indonesia'), 'Where in Indonesia?');
      expect(whereQuestion(''), 'Where are you going?');
    });

    test('links into trip setup and back from sign-in', () {
      expect(planTripFromStory('bali-slow-week'), '/plans/new?story=bali-slow-week');
      expect(planTripInCountry('id'), '/plans/new?country=ID');
      final login = signInThen('/plans/new?story=bali');
      expect(Uri.parse(login).queryParameters['next'], '/plans/new?story=bali');
      expect(safeReturnPath(Uri.parse(login).queryParameters['next']), '/plans/new?story=bali');
    });
  });

  group('traveler sign-in page', () {
    Future<GoRouter> pump(WidgetTester tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/login/user',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
          GoRoute(
            path: '/login/user',
            builder: (_, _) => const AuthFormScreen(mode: 'login', intent: 'traveler'),
          ),
          GoRoute(path: '/login/tcc', builder: (_, _) => const Scaffold(body: Text('creator login'))),
        ],
      );
      await tester.pumpWidget(ProviderScope(child: MaterialApp.router(routerConfig: router)));
      // The backdrop keeps animating, so pump a fixed time instead of settling.
      await tester.pump(const Duration(seconds: 2));
      return router;
    }

    testWidgets('offers email, creator and guest ways in', (tester) async {
      await pump(tester);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Sign in'), findsWidgets);
      expect(find.text('Continue as creator'), findsOneWidget);
      expect(find.text('Continue as guest'), findsOneWidget);
    });

    testWidgets('Continue as creator opens creator sign-in', (tester) async {
      await pump(tester);
      await tester.ensureVisible(find.text('Continue as creator'));
      await tester.tap(find.text('Continue as creator'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('creator login'), findsOneWidget);
    });

    testWidgets('Continue as guest goes Home', (tester) async {
      await pump(tester);
      await tester.ensureVisible(find.text('Continue as guest'));
      await tester.tap(find.text('Continue as guest'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('test account buttons show only when configured', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TestLoginButtons(accounts: []),
                  TestLoginButtons(
                    accounts: [
                      TestAccount(
                        label: 'Test traveler',
                        email: 't@b.co',
                        password: 'x',
                        intent: 'traveler',
                        icon: Icons.explore_outlined,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Test accounts'), findsOneWidget);
      expect(find.text('Test traveler'), findsOneWidget);
    });
  });
}
