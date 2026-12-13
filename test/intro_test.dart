import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/features/intro/intro_content.dart';
import 'package:travelhues_mapp/features/intro/intro_screen.dart';
import 'package:travelhues_mapp/features/intro/intro_store.dart';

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
          GoRoute(
            path: '/login/tcc',
            builder: (_, _) => const Scaffold(body: Text('creator login')),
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

    testWidgets('walks the five slides and ends on the account actions', (
      tester,
    ) async {
      await pumpIntro(tester);
      expect(find.text(introSlides[0].title), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);

      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
        expect(find.text(introSlides[i].title), findsOneWidget);
      }

      expect(find.text('Get started'), findsOneWidget);
      expect(find.text('Browse as guest'), findsOneWidget);
      expect(find.text("I'm a creator"), findsOneWidget);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('slides that are not live yet say so', (tester) async {
      await pumpIntro(tester);
      for (var i = 0; i < 3; i++) {
        await next(tester);
      }
      expect(find.text('Coming soon'), findsOneWidget);
      await next(tester);
      expect(find.text('Reminders coming soon'), findsOneWidget);
    });

    testWidgets('Skip on a first run opens sign-in and remembers the tour was seen', (
      tester,
    ) async {
      await pumpIntro(tester);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(find.text('login'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(
        await const FlutterSecureStorage().read(key: 'th_intro_seen'),
        '1',
      );
    });

    testWidgets('Get started opens sign-in with Home behind it', (
      tester,
    ) async {
      await pumpIntro(tester);
      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
      }
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
      expect(find.text('login'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets("I'm a creator opens creator sign-in", (tester) async {
      await pumpIntro(tester);
      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
      }
      await tester.tap(find.text("I'm a creator"));
      await tester.pumpAndSettle();
      expect(find.text('creator login'), findsOneWidget);
    });

    testWidgets('Browse as guest goes straight to Home', (tester) async {
      await pumpIntro(tester);
      for (var i = 1; i < introSlides.length; i++) {
        await next(tester);
      }
      await tester.tap(find.text('Browse as guest'));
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
}
