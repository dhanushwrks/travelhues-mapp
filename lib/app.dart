import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/api_client.dart';
import 'core/env.dart';
import 'core/leave_app.dart';
import 'core/router.dart';
import 'core/session_controller.dart';
import 'core/theme.dart';
import 'features/auth/auth_repository.dart';
import 'features/planner/trip_offline.dart';
import 'features/planner/trip_reminders.dart';
import 'features/trips/push_registration.dart';
import 'features/reels/reels_repository.dart' show reelLink;
import 'features/trips/share_intent.dart';
import 'features/trips/shared_booking.dart';
import 'shared/hue/hue_kit.dart' show hueToast;
import 'shared/hue/hue_looks.dart';

class TravelhuesApp extends ConsumerStatefulWidget {
  const TravelhuesApp({super.key});

  @override
  ConsumerState<TravelhuesApp> createState() => _TravelhuesAppState();
}

class _TravelhuesAppState extends ConsumerState<TravelhuesApp> {
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<SharedIn>? _shareSub;
  StreamSubscription<String>? _tapSub;
  late final _back = AskBeforeLeaving(
    router: () => ref.read(routerProvider),
    session: () => ref.read(sessionProvider).value,
  );

  @override
  void initState() {
    super.initState();
    if (AppEnv.supabaseReady) {
      // Google sign-in returns through Supabase; trade its token for a
      // Travelhues session as soon as it lands.
      try {
        _authSub = Supabase.instance.client.auth.onAuthStateChange.listen(_onAuth);
      } catch (_) {
        // Supabase was not initialised (tests, missing config): email sign-in still works.
      }
    }
    _tapSub = ref.read(reminderPhoneProvider).taps.listen((route) {
      if (mounted) ref.read(routerProvider).push(route);
    });
    _shareSub = sharedIn().listen((shared) {
      if (!mounted) return;
      final router = ref.read(routerProvider);
      final reel = shared.file == null ? reelLink(shared.text) : '';
      if (reel.isNotEmpty) {
        router.go('/account/reels/add?url=${Uri.encodeQueryComponent(reel)}');
        return;
      }
      if (shared.isLink) {
        router.go('/plans/share?text=${Uri.encodeComponent(shared.text.trim())}');
        return;
      }
      if (shared.problem.isNotEmpty) {
        final context = router.routerDelegate.navigatorKey.currentContext;
        if (context != null && context.mounted) hueToast(context, shared.problem);
        return;
      }
      // A confirmation or a ticket: pick the trip, then it is read there.
      ref.read(sharedBookingProvider.notifier).set(shared);
      router.go('/trips/add');
    }, onError: (_) {});
  }

  Future<void> _onAuth(AuthState state) async {
    final token = state.session?.accessToken;
    if (state.event != AuthChangeEvent.signedIn || token == null) return;
    if (ref.read(sessionProvider).value != null) return;
    try {
      final user = state.session!.user;
      if (ref.read(authRepositoryProvider).notTheCreator(user.appMetadata)) {
        ref.read(routerProvider).go('/login/not-creator', extra: user.email ?? '');
        await Supabase.instance.client.auth.signOut();
        return;
      }
      await ref.read(authRepositoryProvider).exchangeSupabaseSession(
            token,
            refreshToken: state.session?.refreshToken ?? '',
          );
    } catch (e) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      if (!mounted) return;
      final context = ref.read(routerProvider).routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        hueToast(context, apiErrorMessage(e, 'Could not sign you in. Try again, or use your email.'));
      }
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _shareSub?.cancel();
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return PushRegistration(
      child: TripSync(
        child: HueLooks(
          builder: (_) => MaterialApp.router(
            title: 'Travelhues',
            debugShowCheckedModeBanner: false,
            theme: buildTravelhuesTheme(),
            // All colours change at once, not only the ones in the theme.
            themeAnimationDuration: Duration.zero,
            routerDelegate: router.routerDelegate,
            routeInformationParser: router.routeInformationParser,
            routeInformationProvider: router.routeInformationProvider,
            backButtonDispatcher: _back,
            // Newer Androids close the app by themselves unless told that the
            // app answers every Back.
            onNavigationNotification: (_) {
              SystemNavigator.setFrameworkHandlesBack(true);
              return true;
            },
          ),
        ),
      ),
    );
  }
}
