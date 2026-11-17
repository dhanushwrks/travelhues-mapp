import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';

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
    required String intent,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {
        'email': email,
        'password': password,
        'intent': intent,
      },
    );
    return _persistAuthPayload(response.data);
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
    return _persistAuthPayload(response.data);
  }

  Future<Session> exchangeSupabaseSession(String accessToken) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/session',
      data: {'accessToken': accessToken},
    );
    return _persistAuthPayload(response.data);
  }

  Future<void> signInWithGoogle() async {
    if (!AppEnv.supabaseReady) {
      throw StateError('Supabase is not configured');
    }
    await Supabase.instance.client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: 'io.supabase.travelhues://login-callback/',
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

  Future<Session> _persistAuthPayload(Map<String, dynamic>? data) async {
    if (data == null) throw StateError('Empty auth response');
    final accessToken = data['accessToken'] as String?;
    final user = data['user'] as Map?;
    if (accessToken == null || user == null) {
      throw StateError('Could not sign in');
    }
    final role = sessionRoleFromString(user['role'] as String?);
    final username = user['username'] as String? ?? '';
    final displayName = user['displayName'] as String? ?? '';
    await _session.save(
      accessToken: accessToken,
      role: role,
      username: username,
      displayName: displayName,
    );
    return Session(
      token: accessToken,
      role: role,
      username: username,
      displayName: displayName,
    );
  }
}
