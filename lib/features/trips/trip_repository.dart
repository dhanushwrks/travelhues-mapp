import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'trip_models.dart';

final tripRepositoryProvider = Provider<TripRepository>((ref) {
  return TripRepository(ref.watch(dioProvider));
});

final tripInfoProvider = FutureProvider.autoDispose.family<TripInfo, String>((ref, slug) {
  return ref.watch(tripRepositoryProvider).trip(slug);
});

final reservationsProvider = FutureProvider.autoDispose.family<List<Reservation>, String>((ref, slug) {
  return ref.watch(tripRepositoryProvider).reservations(slug);
});

final ledgerProvider = FutureProvider.autoDispose.family<Ledger, String>((ref, slug) {
  return ref.watch(tripRepositoryProvider).ledger(slug);
});

/// Travellers, reservations, attachments and expenses for a shared trip.
class TripRepository {
  TripRepository(this._dio);

  final Dio _dio;

  Map<String, dynamic> _map(Response<dynamic> response) =>
      (response.data as Map?)?.cast<String, dynamic>() ?? const {};

  // ── Travellers ──

  Future<TripInfo> trip(String slug) async =>
      TripInfo.fromJson(_map(await _dio.get<dynamic>('/trips/$slug')));

  Future<TripInfo> addMember(String slug, {required String username, required TripRole role}) async =>
      TripInfo.fromJson(_map(await _dio.post<dynamic>(
        '/trips/$slug/members',
        data: {'username': username, 'role': role.name},
      )));

  Future<TripInfo> setRole(String slug, String userId, TripRole role) async =>
      TripInfo.fromJson(_map(await _dio.patch<dynamic>(
        '/trips/$slug/members/$userId',
        data: {'role': role.name},
      )));

  Future<void> removeMember(String slug, String userId) async {
    await _dio.delete<dynamic>('/trips/$slug/members/$userId');
  }

  // ── Reservations ──

  Future<List<Reservation>> reservations(String slug) async {
    final response = await _dio.get<List<dynamic>>('/trips/$slug/reservations');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => Reservation.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<Reservation> saveReservation(String slug, Map<String, dynamic> body, {String? id}) async {
    final response = id == null
        ? await _dio.post<dynamic>('/trips/$slug/reservations', data: body)
        : await _dio.put<dynamic>('/trips/$slug/reservations/$id', data: body);
    return Reservation.fromJson(_map(response));
  }

  Future<void> deleteReservation(String slug, String id) async {
    await _dio.delete<dynamic>('/trips/$slug/reservations/$id');
  }

  Future<void> addAttachment(
    String slug,
    String reservationId, {
    required String fileName,
    required String dataUrl,
  }) async {
    await _dio.post<dynamic>(
      '/trips/$slug/reservations/$reservationId/attachments',
      data: {'fileName': fileName, 'dataUrl': dataUrl},
      options: Options(
        sendTimeout: const Duration(minutes: 3),
        receiveTimeout: const Duration(minutes: 3),
      ),
    );
  }

  Future<void> deleteAttachment(String slug, String reservationId, String id) async {
    await _dio.delete<dynamic>('/trips/$slug/reservations/$reservationId/attachments/$id');
  }

  /// A short-lived address a browser can open without signing in.
  Future<String> attachmentUrl(String slug, String attachmentId) async {
    final response = await _dio.get<dynamic>('/trips/$slug/attachments/$attachmentId/link');
    return mediaUrl(_map(response)['url'] as String? ?? '');
  }

  // ── Expenses ──

  Future<Ledger> ledger(String slug) async =>
      Ledger.fromJson(_map(await _dio.get<dynamic>('/trips/$slug/expenses')));

  Future<Ledger> saveExpense(String slug, Map<String, dynamic> body, {String? id}) async {
    final response = id == null
        ? await _dio.post<dynamic>('/trips/$slug/expenses', data: body)
        : await _dio.put<dynamic>('/trips/$slug/expenses/$id', data: body);
    return Ledger.fromJson(_map(response));
  }

  Future<Ledger> deleteExpense(String slug, String id) async =>
      Ledger.fromJson(_map(await _dio.delete<dynamic>('/trips/$slug/expenses/$id')));

  Future<Ledger> settle(
    String slug, {
    required String from,
    required String to,
    required double amountInr,
  }) async =>
      Ledger.fromJson(_map(await _dio.post<dynamic>(
        '/trips/$slug/settlements',
        data: {'fromUserId': from, 'toUserId': to, 'amountInr': amountInr},
      )));

  Future<Ledger> deleteSettlement(String slug, String id) async =>
      Ledger.fromJson(_map(await _dio.delete<dynamic>('/trips/$slug/settlements/$id')));

  // ── Setup ──

  Future<void> saveDetails(String slug, Map<String, dynamic> body) async {
    await _dio.put<dynamic>('/trips/$slug/details', data: body);
  }

  Future<Map<String, dynamic>> applyItinerary(
    String slug, {
    required String sourceStorySlug,
    required String itinerarySlug,
    required int days,
  }) async =>
      _map(await _dio.post<dynamic>(
        '/trips/$slug/apply-itinerary',
        data: {'sourceStorySlug': sourceStorySlug, 'itinerarySlug': itinerarySlug, 'days': days},
      ));

  Future<TransportLookup> lookupTransport({
    required String mode,
    required String pnr,
    String date = '',
  }) async {
    final data = _map(await _dio.post<dynamic>(
      '/trips/lookup/transport',
      data: {'mode': mode, 'pnr': pnr, if (date.isNotEmpty) 'date': date},
    ));
    final leg = data['leg'];
    return TransportLookup(
      available: data['available'] as bool? ?? false,
      simulated: data['simulated'] as bool? ?? false,
      leg: leg is Map ? leg.cast<String, dynamic>() : null,
    );
  }

  Future<PendingInvite> createInvite(String slug, {required TripRole role}) async =>
      PendingInvite.fromJson(_map(await _dio.post<dynamic>(
        '/trips/$slug/invites',
        data: {'role': role == TripRole.editor ? 'editor' : 'viewer'},
      )));

  Future<TripInvitePreview> inviteCard(String token) async =>
      TripInvitePreview.fromJson(_map(await _dio.get<dynamic>('/trip-invites/$token/card')));

  Future<TripInvitePreview> previewInvite(String token) async =>
      TripInvitePreview.fromJson(_map(await _dio.get<dynamic>('/trip-invites/$token')));

  Future<String> acceptInvite(String token) async {
    final data = _map(await _dio.post<dynamic>('/trip-invites/$token/accept'));
    return data['slug'] as String? ?? '';
  }

  Future<List<TripInboxItem>> inbox(String slug) async {
    final response = await _dio.get<List<dynamic>>('/trips/$slug/inbox');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => TripInboxItem.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<TripInboxItem> addInbox(String slug, {required String url, String note = ''}) async =>
      TripInboxItem.fromJson(_map(await _dio.post<dynamic>(
        '/trips/$slug/inbox',
        data: {'url': url, if (note.isNotEmpty) 'note': note},
      )));

  Future<void> placeInbox(String slug, String id, int day) async {
    await _dio.post<dynamic>('/trips/$slug/inbox/$id/place', data: {'day': day});
  }

  Future<String> findFromInbox(String slug, String id) async {
    final data = _map(await _dio.post<dynamic>('/trips/$slug/inbox/$id/find'));
    return data['title'] as String? ?? '';
  }

  Future<void> deleteInbox(String slug, String id) async {
    await _dio.delete<dynamic>('/trips/$slug/inbox/$id');
  }

  Future<List<TripAttachment>> documents(String slug) async {
    final response = await _dio.get<List<dynamic>>('/trips/$slug/documents');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => TripAttachment.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<TripAttachment> addDocument(String slug, {required String fileName, required String dataUrl}) async {
    final response = await _dio.post<dynamic>(
      '/trips/$slug/documents',
      data: {'fileName': fileName, 'dataUrl': dataUrl},
      options: Options(sendTimeout: const Duration(minutes: 3), receiveTimeout: const Duration(minutes: 3)),
    );
    return TripAttachment.fromJson(_map(response));
  }

  Future<void> deleteDocument(String slug, String id) async {
    await _dio.delete<dynamic>('/trips/$slug/documents/$id');
  }

  Future<List<TripMessage>> messages(String slug, {String after = ''}) async {
    final response = await _dio.get<List<dynamic>>(
      '/trips/$slug/messages',
      queryParameters: {if (after.isNotEmpty) 'after': after},
    );
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => TripMessage.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<TripMessage> postMessage(
    String slug,
    String body, {
    String kind = 'text',
    String attachmentId = '',
  }) async =>
      TripMessage.fromJson(_map(await _dio.post<dynamic>(
        '/trips/$slug/messages',
        data: {
          'body': body,
          'kind': kind,
          if (attachmentId.isNotEmpty) 'attachmentId': attachmentId,
        },
      )));

  Future<void> registerDevice({
    required String token,
    required String platform,
    required String provider,
  }) async {
    await _dio.post<dynamic>(
      '/me/devices',
      data: {'token': token, 'platform': platform, 'provider': provider},
    );
  }
}

class TransportLookup {
  const TransportLookup({required this.available, required this.simulated, this.leg});

  final bool available;
  final bool simulated;
  final Map<String, dynamic>? leg;
}

class TripInvitePreview {
  const TripInvitePreview({
    required this.title,
    required this.destination,
    required this.role,
    required this.expired,
    required this.full,
    required this.alreadyMember,
  });

  final String title;
  final String destination;
  final String role;
  final bool expired;
  final bool full;
  final bool alreadyMember;

  factory TripInvitePreview.fromJson(Map<String, dynamic> json) => TripInvitePreview(
        title: json['title'] as String? ?? 'Trip',
        destination: json['destination'] as String? ?? '',
        role: json['role'] as String? ?? 'viewer',
        expired: json['expired'] as bool? ?? false,
        full: json['full'] as bool? ?? false,
        alreadyMember: json['alreadyMember'] as bool? ?? false,
      );
}

class TripInboxItem {
  const TripInboxItem({
    required this.id,
    required this.type,
    required this.url,
    required this.ogTitle,
    required this.ogImage,
    required this.note,
    required this.dayRef,
  });

  final String id;
  final String type;
  final String url;
  final String ogTitle;
  final String ogImage;
  final String note;
  final int? dayRef;

  factory TripInboxItem.fromJson(Map<String, dynamic> json) => TripInboxItem(
        id: json['id'] as String? ?? '',
        type: json['type'] as String? ?? 'link',
        url: json['url'] as String? ?? '',
        ogTitle: json['ogTitle'] as String? ?? '',
        ogImage: json['ogImage'] as String? ?? '',
        note: json['note'] as String? ?? '',
        dayRef: (json['dayRef'] as num?)?.toInt(),
      );
}

class TripMessage {
  const TripMessage({
    required this.id,
    required this.senderId,
    required this.displayName,
    required this.kind,
    required this.body,
    required this.createdAt,
    this.attachmentId = '',
  });

  final String id;
  final String senderId;
  final String displayName;
  final String kind;
  final String body;
  final String createdAt;
  final String attachmentId;

  factory TripMessage.fromJson(Map<String, dynamic> json) => TripMessage(
        id: json['id'] as String? ?? '',
        senderId: json['senderId'] as String? ?? '',
        displayName: json['displayName'] as String? ?? '',
        kind: json['kind'] as String? ?? 'text',
        body: json['body'] as String? ?? '',
        createdAt: json['createdAt'] as String? ?? '',
        attachmentId: json['attachmentId'] as String? ?? '',
      );
}
