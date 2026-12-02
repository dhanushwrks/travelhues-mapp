import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
import 'core/router.dart';
import 'core/session_controller.dart';
import 'core/theme.dart';
import 'features/auth/auth_repository.dart';
import 'features/trips/push_registration.dart';
import 'features/trips/share_intent.dart';

class TravelhuesApp extends ConsumerStatefulWidget {
  const TravelhuesApp({super.key});

  @override
  ConsumerState<TravelhuesApp> createState() => _TravelhuesAppState();
}

class _TravelhuesAppState extends ConsumerState<TravelhuesApp> {
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<String>? _shareSub;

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
    _shareSub = sharedText().listen((text) {
      final link = text.trim();
      if (!mounted || link.isEmpty) return;
      ref.read(routerProvider).go('/plans/share?text=${Uri.encodeComponent(link)}');
    }, onError: (_) {});
  }

  Future<void> _onAuth(AuthState state) async {
    final token = state.session?.accessToken;
    if (state.event != AuthChangeEvent.signedIn || token == null) return;
    if (ref.read(sessionProvider).value != null) return;
    try {
      await ref.read(authRepositoryProvider).exchangeSupabaseSession(
            token,
            refreshToken: state.session?.refreshToken ?? '',
          );
    } catch (_) {
      await Supabase.instance.client.auth.signOut();
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _shareSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return PushRegistration(
      child: MaterialApp.router(
        title: 'Travelhues',
        debugShowCheckedModeBanner: false,
        theme: buildTravelhuesTheme(),
        routerConfig: router,
      ),
    );
  }
}
