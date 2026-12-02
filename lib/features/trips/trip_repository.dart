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
}
