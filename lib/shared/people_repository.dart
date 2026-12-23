import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/session.dart';
import '../features/auth/auth_repository.dart';
import 'models/people.dart';
import 'models/person.dart';
import 'models/story.dart';

final peopleRepositoryProvider = Provider<PeopleRepository>((ref) {
  return PeopleRepository(
    ref.watch(dioProvider),
    ref.watch(authRepositoryProvider),
  );
});

/// Profiles, onboarding (waitlist / invite), saved marks and the admin desk.
class PeopleRepository {
  PeopleRepository(this._dio, this._auth);

  final Dio _dio;
  final AuthRepository _auth;

  // ── Profiles ────────────────────────────────────────────────────────────

  Future<Person?> loadProfile(String username) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/profiles/${Uri.encodeComponent(username)}',
      );
      final data = response.data;
      return data == null ? null : Person.fromJson(data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<Person> updateMe(Map<String, dynamic> patch) async {
    final response = await _dio.patch<Map<String, dynamic>>('/me', data: patch);
    return Person.fromJson(response.data ?? const {});
  }

  /// Sets a first password (Google-only accounts) or changes the current one.
  Future<void> changePassword({
    required String password,
    required String confirmPassword,
    String? currentPassword,
  }) async {
    await _dio.post<dynamic>(
      '/me/password',
      data: {
        'password': password,
        'confirmPassword': confirmPassword,
        'currentPassword': ?currentPassword,
      },
    );
  }

  /// Hides the account and everything it published until the next sign-in.
  Future<void> disableMe() async {
    await _dio.post<dynamic>('/me/disable');
  }

  /// Deletes the account, trips, bookings and files for good. The server says
  /// no while a paid order is unfinished.
  Future<void> deleteMe() async {
    await _dio.delete<dynamic>('/me');
  }

  /// `true` when the handle is free. Needs a signed-in session.
  Future<bool> usernameAvailable(String username) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/usernames/${Uri.encodeComponent(username)}/available',
    );
    return response.data?['available'] == true;
  }

  // ── Marks (saved library) ───────────────────────────────────────────────

  Future<List<ContentMark>> loadMarks() async {
    final response = await _dio.get<Map<String, dynamic>>('/marks');
    final marks = response.data?['marks'] as List? ?? const [];
    return marks
        .whereType<Map>()
        .map((e) => ContentMark.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  // ── Countries ───────────────────────────────────────────────────────────

  /// Every country the API knows (not just the ones open for stories).
  Future<List<CountryItem>> loadAllCountries() async {
    final response = await _dio.get<List<dynamic>>('/countries');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => CountryItem.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  // ── Creator onboarding ──────────────────────────────────────────────────

  Future<void> submitWaitlist(Map<String, dynamic> body) async {
    await _dio.post<dynamic>('/waitlist', data: body);
  }

  Future<InviteLookup> lookupInvite(String token) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/invites/${Uri.encodeComponent(token)}',
      );
      // Waitlist answers, with what the desk typed for this invite on top.
      final waitlist = response.data?['prefill'];
      final desk = response.data?['creator'];
      final prefill = {
        if (waitlist is Map) ...waitlist,
        if (desk is Map) ...{
          if ('${desk['displayName'] ?? ''}'.isNotEmpty)
            'name': desk['displayName'],
          if ('${desk['handle'] ?? ''}'.isNotEmpty) 'handle': desk['handle'],
          if (desk['social'] is Map) 'socials': [desk['social']],
        },
      };
      return InviteLookup.open(
        prefill.isNotEmpty
            ? InvitePrefill.fromJson(prefill.cast<String, dynamic>())
            : null,
      );
    } on DioException catch (e) {
      return InviteLookup.closed(
        apiErrorMessage(e, 'Ask the desk for a new invite.'),
      );
    }
  }

  /// Creates the creator account and signs them in.
  Future<Session> redeemInvite(String token, Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/invites/${Uri.encodeComponent(token)}/redeem',
      data: body,
    );
    return _auth.persistAuthPayload(response.data);
  }

  // ── Creator studio ──────────────────────────────────────────────────────

  Future<Story> createStory(Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/stories',
      data: body,
    );
    return Story.fromJson(response.data ?? const {});
  }

  // ── Admin ───────────────────────────────────────────────────────────────

  Future<List<WaitlistEntry>> loadWaitlist() async {
    final response = await _dio.get<List<dynamic>>('/admin/waitlist');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => WaitlistEntry.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<void> setWaitlistStatus(String id, String status) async {
    await _dio.post<dynamic>(
      '/admin/waitlist/$id/status',
      data: {'status': status},
    );
  }

  Future<List<CreatorInvite>> loadInvites() async {
    final response = await _dio.get<List<dynamic>>('/admin/invites');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => CreatorInvite.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<CreatorInvite> createInvite({
    required String waitlistId,
    int expiresInDays = 7,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/admin/invites',
      data: {'waitlistId': waitlistId, 'expiresInDays': expiresInDays},
    );
    return CreatorInvite.fromJson(response.data ?? const {});
  }

  Future<void> revokeInvite(String token) async {
    await _dio.delete<dynamic>('/admin/invites/${Uri.encodeComponent(token)}');
  }
}
