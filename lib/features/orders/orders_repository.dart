import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../creator_studio/studio_api.dart';
import '../trips/attachment_picker.dart';
import 'live_events.dart';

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
/// What a traveller booked.
final myOrdersProvider =
    AsyncNotifierProvider.autoDispose<OrderList, List<Json>>(
      () => OrderList((repo) => repo.mine()),
    );

/// What travellers booked with this creator: DMs, calls and plans.
final creatorOrdersProvider =
    AsyncNotifierProvider.autoDispose<OrderList, List<Json>>(
      () => OrderList((repo) => repo.forCreator()),
    );
final orderProvider = AsyncNotifierProvider.autoDispose
    .family<OrderNotifier, Json, String>(OrderNotifier.new);
final orderMessagesProvider = AsyncNotifierProvider.autoDispose
    .family<ThreadNotifier, List<Json>, String>(ThreadNotifier.new);

/// Orders of one side. What comes in live is put in its place.
class OrderList extends AsyncNotifier<List<Json>> {
  OrderList(this._load);
  final Future<List<Json>> Function(OrdersRepository repo) _load;

  @override
  Future<List<Json>> build() => _load(ref.watch(ordersRepositoryProvider));

  void put(Json order) {
    final now = state.value;
    if (now == null) return;
    final at = now.indexWhere((o) => o.s('id') == order.s('id'));
    state = AsyncData(
      at < 0
          ? [order, ...now]
          : [for (final (i, o) in now.indexed) i == at ? order : o],
    );
  }
}

class OrderNotifier extends AsyncNotifier<Json> {
  OrderNotifier(this.id);
  final String id;

  @override
  Future<Json> build() => ref.watch(ordersRepositoryProvider).one(id);

  void put(Json order) => state = AsyncData(order);
}

/// The messages of one order, oldest first.
class ThreadNotifier extends AsyncNotifier<List<Json>> {
  ThreadNotifier(this.id);
  final String id;

  @override
  Future<List<Json>> build() => ref.watch(ordersRepositoryProvider).messages(id);

  /// A new one, or one that changed because its file was taken back.
  void put(Json message) {
    final now = state.value;
    // Still loading: it comes with the rest, or was too late for it.
    if (now == null) return ref.invalidateSelf();
    final at = now.indexWhere(
      (m) => m.s('id').isNotEmpty && m.s('id') == message.s('id'),
    );
    state = AsyncData(
      at < 0
          ? [...now, message]
          : [for (final (i, m) in now.indexed) i == at ? message : m],
    );
  }
}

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
  Future<List<Json>> forCreator() async => _l(
    await _dio.get<dynamic>(
      '/me/creator/orders',
      queryParameters: {'kind': 'dm,call,custom_plan,plan_review'},
    ),
  );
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

  /// [messageId] is made here, so sending it again never makes a second one.
  Future<Json> send(String id, String body, {required String messageId}) async =>
      _m(
        await _dio.post<dynamic>(
          '/orders/$id/messages',
          data: {'id': messageId, 'body': body},
        ),
      );

  /// Everything that happens to their orders, for as long as it is listened to.
  /// Fails when the line is lost: nothing for over a minute counts as lost.
  Stream<LiveEvent> live() async* {
    final stop = CancelToken();
    try {
      final response = await _dio.get<ResponseBody>(
        '/me/orders/live',
        cancelToken: stop,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 70),
          // Packed, events would wait for each other.
          headers: {
            'Accept': 'text/event-stream',
            'Accept-Encoding': 'identity',
          },
        ),
      );
      yield* readEvents(response.data!.stream);
    } finally {
      stop.cancel();
    }
  }

  /// The other one sees "typing". [seen]: this side has read what is there.
  Future<void> typing(String id) async =>
      _dio.post<dynamic>('/orders/$id/typing');
  Future<void> seen(String id) async => _dio.post<dynamic>('/orders/$id/seen');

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
