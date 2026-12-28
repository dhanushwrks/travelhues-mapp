import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import 'social_sign_in.dart' show SocialAccount;

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref);
});

class AuthRepository {
  AuthRepository(this._ref);

  final Ref _ref;

  Dio get _dio => _ref.read(dioProvider);
  SessionController get _session => _ref.read(sessionProvider.notifier);

  Future<Session> login({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {
        'email': email,
        'password': password,
      },
    );
    return persistAuthPayload(response.data);
  }

  /// Emails a code when that address has an account. Nobody is told which.
  Future<void> forgotPassword(String email) => _dio.post<dynamic>(
    '/auth/password/forgot',
    data: {'email': email},
  );

  /// Sets the new password and signs them in, traveller or creator.
  Future<Session> newPassword({
    required String email,
    required String code,
    required String password,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/password/reset',
      data: {'email': email, 'code': code, 'password': password},
    );
    return persistAuthPayload(response.data);
  }

  Future<Session> signup({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/signup',
      data: {
        'email': email,
        'password': password,
        'displayName': displayName,
        'role': 'traveler',
      },
    );
    return persistAuthPayload(response.data);
  }

  Future<Session> exchangeSupabaseSession(String accessToken, {String refreshToken = ''}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/session',
      data: {
        'accessToken': accessToken,
        if (refreshToken.isNotEmpty) 'refreshToken': refreshToken,
      },
    );
    return persistAuthPayload(response.data);
  }

  Future<void> signInWith(SocialAccount account) async {
    if (!AppEnv.supabaseReady) {
      throw StateError('Supabase is not configured');
    }
    // Supabase only allows the website as a return address, so the browser lands
    // there with the token in the hash. The site hands that straight back to
    // the app. Implicit flow is required: the phone holds no PKCE verifier
    // the website could use.
    await Supabase.instance.client.auth.signInWithOAuth(
      switch (account) {
        SocialAccount.google => OAuthProvider.google,
        SocialAccount.facebook => OAuthProvider.facebook,
      },
      redirectTo: AppEnv.webBaseUrl,
      // Many people have two Google accounts: always let them choose.
      queryParams: account == SocialAccount.google ? const {'prompt': 'select_account'} : null,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  Future<void> logout() async {
    try {
      if (AppEnv.supabaseReady) {
        await Supabase.instance.client.auth.signOut();
      }
    } catch (_) {}
    await _session.clear();
  }

  Future<Session> persistAuthPayload(Map<String, dynamic>? data) async {
    if (data == null) throw StateError('Empty auth response');
    final accessToken = data['accessToken'] as String?;
    final user = data['user'] as Map?;
    if (accessToken == null || user == null) {
      throw StateError('Could not sign in');
    }
    // Everyone starts on the traveller side; creators switch from there.
    final account = sessionRoleFromString(user['role'] as String?);
    final creator = account == SessionRole.tcc;
    final role = creator ? SessionRole.traveler : account;
    final username = user['username'] as String? ?? '';
    final displayName = user['displayName'] as String? ?? '';
    final refreshToken = data['refreshToken'] as String? ?? '';
    await _session.save(
      accessToken: accessToken,
      refreshToken: refreshToken,
      role: role,
      username: username,
      displayName: displayName,
      creator: creator,
    );
    return Session(
      token: accessToken,
      refreshToken: refreshToken,
      role: role,
      username: username,
      displayName: displayName,
      creator: creator,
    );
  }
}
