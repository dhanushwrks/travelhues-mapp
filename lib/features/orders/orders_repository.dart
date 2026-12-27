import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../creator_studio/studio_api.dart';
import '../trips/attachment_picker.dart';

final ordersRepositoryProvider = Provider<OrdersRepository>(
  (ref) => OrdersRepository(ref.watch(dioProvider)),
);

/// The shop side of a creator page: trips, promo items and services.
final creatorPageProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, username) => ref.watch(ordersRepositoryProvider).page(username),
);
final callSlotsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, username) => ref.watch(ordersRepositoryProvider).slots(username),
);
final myOrdersProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(ordersRepositoryProvider).mine(),
);
final orderProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, id) => ref.watch(ordersRepositoryProvider).one(id),
);
final orderMessagesProvider = FutureProvider.autoDispose
    .family<List<Json>, String>(
      (ref, id) => ref.watch(ordersRepositoryProvider).messages(id),
    );

/// Bookings between a traveler and a creator (`/orders`, `/me/creator/orders`).
class OrdersRepository {
  OrdersRepository(this._dio);
  final Dio _dio;

  Json _m(Response<dynamic> r) => (r.data as Map).cast<String, dynamic>();
  List<Json> _l(Response<dynamic> r) => (r.data as List)
      .whereType<Map>()
      .map((e) => e.cast<String, dynamic>())
      .toList();
  String _u(String v) => Uri.encodeComponent(v);

  Future<Json> page(String username) async =>
      _m(await _dio.get<dynamic>('/creators/${_u(username)}/page'));
  Future<List<Json>> slots(String username) async =>
      _l(await _dio.get<dynamic>('/creators/${_u(username)}/slots'));

  Future<List<Json>> mine() async => _l(await _dio.get<dynamic>('/me/orders'));
  Future<Json> one(String id) async =>
      _m(await _dio.get<dynamic>('/orders/$id'));

  /// Makes the order and returns it, waiting for payment.
  Future<Json> create(String kind, String creator, Json details) async => _m(
    await _dio.post<dynamic>(
      '/orders',
      data: {'kind': kind, 'creator': creator, 'details': details},
    ),
  ).m('order');

  /// Test payment. A real gateway replaces this step.
  Future<void> payTest(String id) async => _dio.post<dynamic>(
    '/payments/mock/$id/confirm',
    data: {'outcome': 'success'},
  );
  Future<void> cancel(String id) async =>
      _dio.post<dynamic>('/orders/$id/cancel');
  Future<void> complete(String id) async =>
      _dio.post<dynamic>('/orders/$id/complete');

  Future<List<Json>> messages(String id) async =>
      _l(await _dio.get<dynamic>('/orders/$id/messages'));
  Future<void> send(String id, String body) async =>
      _dio.post<dynamic>('/orders/$id/messages', data: {'body': body});

  // Files in a Priority DM.
  Future<void> askForFiles(String id, String note) async => _dio.post<dynamic>(
    '/me/creator/orders/$id/ask-files',
    data: {'note': note},
  );
  Future<void> sendFile(
    String id,
    PickedFile file, {
    void Function(double done)? onProgress,
  }) async => _dio.post<dynamic>(
    '/orders/$id/files',
    data: file.bytes,
    options: Options(
      headers: {
        Headers.contentLengthHeader: file.bytes.length,
        'X-File-Name': _u(file.name),
      },
      contentType: file.mimeType,
      sendTimeout: const Duration(minutes: 5),
      receiveTimeout: const Duration(minutes: 1),
    ),
    onSendProgress: (done, _) => onProgress?.call(done / file.bytes.length),
  );
  Future<void> removeFile(String id, String fileId) async =>
      _dio.delete<dynamic>('/orders/$id/files/$fileId');
  Future<String> fileLink(String id, String fileId) async =>
      _m(await _dio.get<dynamic>('/orders/$id/files/$fileId/link')).s('url');

  // Creator side.
  Future<void> accept(String id) async =>
      _dio.post<dynamic>('/me/creator/orders/$id/accept');
  Future<void> decline(String id, String reason) async => _dio.post<dynamic>(
    '/me/creator/orders/$id/decline',
    data: {'reason': reason},
  );
  Future<void> deliver(
    String id, {
    String tripId = '',
    String message = '',
  }) async => _dio.post<dynamic>(
    '/me/creator/orders/$id/deliver',
    data: {
      if (tripId.isNotEmpty) 'tripId': tripId,
      if (message.isNotEmpty) 'message': message,
    },
  );
  Future<void> meetingLink(String id, String url) async => _dio.put<dynamic>(
    '/me/creator/orders/$id/meeting-link',
    data: {'meetingUrl': url},
  );
}
