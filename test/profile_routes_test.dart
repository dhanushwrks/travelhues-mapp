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

  // The app's real routes, so an old page cannot come back behind a link.
  for (final (role, path, screen) in <(SessionRole?, String, Type)>[
    (SessionRole.traveler, '/me', MeScreen),
    (SessionRole.traveler, '/account', AccountScreen),
    (SessionRole.traveler, '/how', HowItWorksScreen),
    (SessionRole.tcc, '/creator-account', CreatorAccountScreen),
    (SessionRole.tcc, '/account', AccountScreen),
    (SessionRole.tcc, '/u/maya', CreatorProfileScreen),
    // A guest's settings are the sign-in on Me.
    (null, '/account', MeScreen),
  ]) {
    testWidgets('${role?.name ?? 'guest'} at $path', (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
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
      expect(
        find.descendant(
          of: find.byType(screen),
          matching: find.byType(HuePage),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
