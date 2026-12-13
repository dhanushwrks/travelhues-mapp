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

      final router = GoRouter(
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
            path: '/onboarding',
            builder: (_, _) => const Scaffold(body: Text('quiz')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: true,
              ),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows one welcome with Plan my next trip', (tester) async {
      await pumpIntro(tester);
      expect(find.text('Turn the trips you save into a plan.'), findsOneWidget);
      expect(find.text('Answer a few quick questions, or share a reel to start.'), findsOneWidget);
      expect(find.text('Plan my next trip'), findsOneWidget);
      expect(find.text('Browse first'), findsOneWidget);
      expect(find.text('Create account'), findsNothing);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('Plan my next trip opens the quiz and remembers the welcome', (tester) async {
      await pumpIntro(tester);
      await tester.tap(find.text('Plan my next trip'));
      await tester.pumpAndSettle();
      expect(find.text('quiz'), findsOneWidget);
      expect(await const FlutterSecureStorage().read(key: 'th_intro_seen'), '1');
    });

    testWidgets('Browse first goes straight to Home', (tester) async {
      await pumpIntro(tester);
      await tester.tap(find.text('Browse first'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(await const FlutterSecureStorage().read(key: 'th_intro_seen'), '1');
    });

    testWidgets('after sign-in, Browse first continues to where the person was going', (
      tester,
    ) async {
      await pumpIntro(tester, next: '/plans');
      await tester.tap(find.text('Browse first'));
      await tester.pumpAndSettle();
      expect(find.text('plans'), findsOneWidget);
    });

    testWidgets('fits a small phone with very large text', (tester) async {
      await pumpIntro(tester, size: const Size(320, 568), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
