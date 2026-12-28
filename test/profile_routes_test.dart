import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/api_client.dart';
import 'package:travelhues_mapp/core/router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/account/how_it_works_screen.dart';
import 'package:travelhues_mapp/features/account/me_screen.dart';
import 'package:travelhues_mapp/features/auth/login_screens.dart';
import 'package:travelhues_mapp/features/discover/discover_screen.dart';
import 'package:travelhues_mapp/features/creator/creator_account_screen.dart';
import 'package:travelhues_mapp/features/creators/creator_profile_screen.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/models/person.dart';

class _Session extends SessionController {
  _Session(this.role);
  final SessionRole? role;
  @override
  Future<Session?> build() async => role == null
      ? null
      : Session(
          token: 't',
          refreshToken: 'r',
          role: role!,
          username: 'maya',
          displayName: 'Maya',
        );
}

/// Every call fails at once, so the pages draw without a server.
class _Offline extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) =>
      handler.reject(DioException(requestOptions: options));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('without an account every page leads to signing in, and back', () {
    String to(String path) => signInPage(Uri.parse(path));
    expect(to('/'), '/login');
    expect(to('/t/a1?day=2'), '/login?next=%2Ft%2Fa1%3Fday%3D2');
    expect(to('/trips/join/AB12'), '/login?next=%2Ftrips%2Fjoin%2FAB12');
    expect(to('/creator/shop'), '/login?next=%2Fcreator%2Fshop');
    expect(to('/creators'), '/login?next=%2Fcreators');
    for (final open in ['/intro', '/login', '/login/user', '/signup', '/join/received']) {
      expect(openToAll(open), isTrue, reason: open);
    }
    for (final shut in ['/', '/discover', '/how', '/help', '/hues', '/joined', '/loginx']) {
      expect(openToAll(shut), isFalse, reason: shut);
    }
  });

  // The app's real routes, so an old page cannot come back behind a link.
  for (final (role, path, screen) in <(SessionRole?, String, Type)>[
    (SessionRole.traveler, '/me', MeScreen),
    (SessionRole.traveler, '/account', AccountScreen),
    (SessionRole.traveler, '/how', HowItWorksScreen),
    // Two earlier pages that Discover took over.
    (SessionRole.traveler, '/explore', DiscoverScreen),
    (SessionRole.traveler, '/search?q=goa', DiscoverScreen),
    (SessionRole.tcc, '/creator-account', CreatorAccountScreen),
    (SessionRole.tcc, '/account', AccountScreen),
    (SessionRole.tcc, '/u/maya', CreatorProfileScreen),
    // Nothing opens without an account.
    (null, '/', AuthFormScreen),
    (null, '/discover', AuthFormScreen),
    (null, '/u/maya', AuthFormScreen),
    (null, '/state/kerala', AuthFormScreen),
    (null, '/trips/new', AuthFormScreen),
    (null, '/trips/join/AB12', AuthFormScreen),
    (null, '/account', AuthFormScreen),
    (null, '/creator/shop', AuthFormScreen),
    (null, '/signup', AuthFormScreen),
    (null, '/login/user', AuthFormScreen),
    (null, '/login/tcc?next=%2Fcreator%2Fshop', AuthFormScreen),
  ]) {
    testWidgets('${role?.name ?? 'signed out'} at $path', (tester) async {
      FlutterSecureStorage.setMockInitialValues({'th_intro_seen': '1'});
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late GoRouter router;
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            sessionProvider.overrideWith(() => _Session(role)),
            dioProvider.overrideWithValue(Dio()..interceptors.add(_Offline())),
            meProvider.overrideWith(
              (ref) async => role == null
                  ? null
                  : Person.fromJson({
                      'role': role == SessionRole.tcc ? 'tcc' : 'traveler',
                      'username': 'maya',
                      'displayName': 'Maya',
                    }),
            ),
          ],
          child: Consumer(
            builder: (_, ref, _) {
              router = ref.watch(routerProvider);
              return MaterialApp.router(routerConfig: router);
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      router.go(path);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(screen), findsOneWidget);
      if (role != null) {
        expect(
          find.descendant(
            of: find.byType(screen),
            matching: find.byType(HuePage),
          ),
          findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('a link to a creator tab opens the creator side, and the switch leaves it', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'th_intro_seen': '1'});
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late GoRouter router;
    late WidgetRef app;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          sessionProvider.overrideWith(_Both.new),
          dioProvider.overrideWithValue(Dio()..interceptors.add(_Offline())),
          meProvider.overrideWith(
            (ref) async => Person.fromJson({
              'role': 'tcc',
              'username': 'maya',
              'displayName': 'Maya',
            }),
          ),
        ],
        child: Consumer(
          builder: (_, ref, _) {
            app = ref;
            router = ref.watch(routerProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    String at() => router.routerDelegate.currentConfiguration.uri.path;
    SessionRole side() => app.read(sessionProvider).value!.role;
    await settle();
    expect((at(), side()), ('/', SessionRole.traveler));
    router.go('/creator/earn');
    await settle();
    expect((at(), side()), ('/creator/earn', SessionRole.tcc));
    router.go('/creator-account');
    await settle();
    await tester.tap(find.text('Switch to travelling'));
    await settle();
    expect((at(), side()), ('/', SessionRole.traveler));
    router.go('/me');
    await settle();
    await tester.tap(find.text('Switch to creator'));
    await settle();
    expect((at(), side()), ('/storefront', SessionRole.tcc));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}

class _Both extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    creator: true,
    username: 'maya',
    displayName: 'Maya',
  );
}
