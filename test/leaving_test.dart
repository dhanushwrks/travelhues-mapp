import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/leave_app.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/auth/new_password_screen.dart';
import 'package:travelhues_mapp/features/splash/splash.dart';

const _asha = Session(
  token: 't',
  refreshToken: 'r',
  role: SessionRole.traveler,
  username: 'asha',
  displayName: 'Asha Rao',
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The phone's Back, as Android sends it.
Future<void> _back(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  await _settle(tester);
}

class _Auth extends Fake implements AuthRepository {
  final asked = <String>[];
  Object? fails;
  Completer<void>? wait;

  @override
  Future<void> forgotPassword(String email) async {
    if (fails case final e?) throw e;
    asked.add('code $email');
  }

  @override
  Future<Session> newPassword({
    required String email,
    required String code,
    required String password,
  }) async {
    if (fails case final e?) throw e;
    asked.add('new $email $code $password');
    return _asha;
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Back', () {
    late GoRouter router;
    late int closed;

    Future<void> open(WidgetTester tester, String at, Session? who) async {
      closed = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') closed += 1;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      Widget page(String name) => Scaffold(body: Text(name));
      router = GoRouter(
        initialLocation: at,
        routes: [
          for (final (path, name) in [
            ('/', 'Home'),
            ('/trips', 'Trips'),
            ('/more', 'More'),
            ('/login', 'Sign in'),
          ])
            GoRoute(path: path, builder: (_, _) => page(name)),
        ],
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: router.routerDelegate,
          routeInformationParser: router.routeInformationParser,
          routeInformationProvider: router.routeInformationProvider,
          backButtonDispatcher: AskBeforeLeaving(
            router: () => router,
            session: () => who,
          ),
        ),
      );
      await _settle(tester);
    }

    testWidgets('closes pages, then goes home, then asks', (tester) async {
      await open(tester, '/trips', _asha);
      router.push('/more').ignore();
      await _settle(tester);
      await _back(tester);
      expect(find.text('Trips'), findsOneWidget);
      await _back(tester);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Leaving already?'), findsNothing);

      await _back(tester);
      expect(find.text('Leaving already?'), findsOneWidget);
      await tester.tap(find.text('Stay'));
      await _settle(tester);
      expect(find.text('Leaving already?'), findsNothing);
      expect(closed, 0);

      // Back while it asks closes the question, not the app.
      await _back(tester);
      await _back(tester);
      expect(find.text('Leaving already?'), findsNothing);
      expect(closed, 0);

      await _back(tester);
      await tester.tap(find.text('Leave'));
      await _settle(tester);
      expect(closed, 1);
    });

    testWidgets('signed out it asks on the sign-in page', (tester) async {
      await open(tester, '/login', null);
      await _back(tester);
      expect(find.text('Leaving already?'), findsOneWidget);
      expect(find.textContaining('Everything is saved'), findsNothing);
    });
  });

  group('the splash', () {
    testWidgets('stays until the app is ready, then makes room', (
      tester,
    ) async {
      final ready = Completer<Widget>();
      await tester.pumpWidget(SplashGate(load: () => ready.future));
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(Splash.tagline), findsOneWidget);
      ready.complete(const MaterialApp(home: Text('Home')));
      await tester.pump();
      await tester.pump();
      expect(find.text('Home'), findsOneWidget);
      await _settle(tester);
      expect(find.byType(Splash), findsNothing);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('can be read when the phone is quick', (tester) async {
      await tester.pumpWidget(
        SplashGate(load: () async => const MaterialApp(home: Text('Home'))),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(Splash.tagline), findsOneWidget);
      expect(find.text('Home'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.byType(Splash), findsNothing);
    });

    testWidgets('stands still for who asked for less motion', (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Splash(),
          ),
        ),
      );
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text(Splash.tagline), findsOneWidget);
    });
  });

  group('a new password', () {
    late List<String> went;
    Future<void> open(
      WidgetTester tester,
      _Auth auth, {
      String next = '',
    }) async {
      went = [];
      final router = GoRouter(
        initialLocation: '/new-password',
        routes: [
          GoRoute(
            path: '/new-password',
            builder: (_, _) => NewPasswordScreen(
              email: 'asha@example.com',
              next: next.isEmpty ? null : next,
            ),
          ),
        ],
        errorBuilder: (_, state) {
          went.add('${state.uri}');
          return const Scaffold(body: Text('elsewhere'));
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(auth)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await _settle(tester);
    }

    testWidgets('by a code from the email', (tester) async {
      final auth = _Auth();
      await open(tester, auth, next: '/trips');
      expect(find.text('asha@example.com'), findsOneWidget);
      await tester.tap(find.text('Send me a code'));
      await _settle(tester);
      expect(
        find.textContaining('If asha@example.com has an account'),
        findsOne,
      );
      // Another code only after a minute.
      expect(find.textContaining('ask again in'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '12 34');
      await tester.tap(find.text('Save and sign in'));
      await _settle(tester);
      expect(find.text('Type the 6 digits from the email'), findsOneWidget);
      await tester.enterText(fields.at(0), '123456');
      await tester.enterText(fields.at(1), 'short');
      await tester.tap(find.text('Save and sign in'));
      await _settle(tester);
      expect(find.textContaining('at least 6 characters'), findsWidgets);
      expect(auth.asked, ['code asha@example.com']);
      await tester.enterText(fields.at(1), 'made-up-one');
      await tester.tap(find.text('Save and sign in'));
      await _settle(tester);
      expect(auth.asked.last, 'new asha@example.com 123456 made-up-one');
      // The same way in as after any sign-in.
      expect(went.last, '/welcome?new=1&next=%2Ftrips');
    });

    testWidgets('says what went wrong, and the email can be changed', (
      tester,
    ) async {
      final auth = _Auth();
      await open(tester, auth);
      await tester.tap(find.text('Send me a code'));
      await _settle(tester);
      auth.fails = DioException(
        requestOptions: RequestOptions(),
        response: Response(
          requestOptions: RequestOptions(),
          statusCode: 400,
          data: {'message': 'That code is not right, or it is too old'},
        ),
      );
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '123456');
      await tester.enterText(fields.at(1), 'made-up-one');
      await tester.tap(find.text('Save and sign in'));
      await _settle(tester);
      expect(find.textContaining('That code is not right'), findsOneWidget);
      expect(went, isEmpty);
      await _back(tester);
      expect(find.text('Send me a code'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
    });
  });
}
