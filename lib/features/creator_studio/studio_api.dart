import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../../core/api_client.dart';

/// Creator studio API (`/me/studio/*`, plus the commerce inbox).
/// Responses are small and read in a handful of places, so they stay maps
/// with typed accessors in [J].
typedef Json = Map<String, dynamic>;

final studioApiProvider = Provider<StudioApi>(
  (ref) => StudioApi(ref.watch(dioProvider)),
);

final studioSummaryProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(studioApiProvider).summary(),
);
final studioEarningsProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(studioApiProvider).earnings(),
);
final studioTripsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(studioApiProvider).trips(),
);
final studioTripProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, id) => ref.watch(studioApiProvider).trip(id),
);
final studioGroupsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(studioApiProvider).groups(),
);
final studioGroupProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, id) => ref.watch(studioApiProvider).group(id),
);
final studioProductsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(studioApiProvider).products(),
);
final studioOffersProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(studioApiProvider).offers(),
);
final studioLayoutProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(studioApiProvider).layout(),
);
final studioSetupProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(studioApiProvider).setup(),
);
final studioServicesProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(studioApiProvider).services(),
);
final studioHoursProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(studioApiProvider).availability(),
);
final studioVideosProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(studioApiProvider).videos(),
);
final studioInboxProvider = FutureProvider.autoDispose
    .family<List<Json>, String>(
      (ref, kind) => ref.watch(studioApiProvider).orders(kind),
    );

/// After a trip was made, published or deleted: every page that lists them.
void refreshStudioTrips(WidgetRef ref) {
  ref.invalidate(studioTripsProvider);
  ref.invalidate(studioTripProvider);
  ref.invalidate(studioSummaryProvider);
  ref.invalidate(studioSetupProvider);
}

class StudioApi {
  StudioApi(this._dio);
  final Dio _dio;

  Json _m(Response<dynamic> r) => (r.data as Map).cast<String, dynamic>();
  List<Json> _l(Response<dynamic> r) => (r.data as List)
      .whereType<Map>()
      .map((e) => e.cast<String, dynamic>())
      .toList();

  Future<Json> summary() async => _m(await _dio.get<dynamic>('/me/studio'));
  Future<Json> earnings() async =>
      _m(await _dio.get<dynamic>('/me/studio/earnings'));
  Future<List<Json>> trips() async =>
      _l(await _dio.get<dynamic>('/me/studio/trips'));
  Future<Json> trip(String id) async =>
      _m(await _dio.get<dynamic>('/me/studio/trips/$id'));

  /// The plan where the days of a trip are changed.
  Future<String> tripPlan(String id) async =>
      _m(await _dio.post<dynamic>('/me/studio/trips/$id/plan')).s('planId');

  /// Puts the days as they are in the planner on the creator's page.
  Future<Json> publishTrip(String id, Json body) async =>
      _m(await _dio.post<dynamic>('/me/studio/trips/$id/publish', data: body));
  Future<Json> patchTrip(String id, Json body) async =>
      _m(await _dio.patch<dynamic>('/me/studio/trips/$id', data: body));

  /// A picture for a place or a note, as a `data:` URL. Answers with where it
  /// is now; one that ends up nowhere is deleted after a day.
  Future<String> sendPhoto(String dataUrl) async => _m(
    await _dio.post<dynamic>('/me/studio/photo', data: {'dataUrl': dataUrl}),
  ).s('url');

  Future<Json> saveNote(String tripId, Json body) async =>
      _m(await _dio.put<dynamic>('/me/studio/trips/$tripId/notes', data: body));
  Future<Json> removeNote(String tripId, String noteId) async => _m(
    await _dio.delete<dynamic>('/me/studio/trips/$tripId/notes/$noteId'),
  );

  Future<List<Json>> groups() async =>
      _l(await _dio.get<dynamic>('/me/studio/groups'));
  Future<Json> group(String id) async =>
      _m(await _dio.get<dynamic>('/me/studio/groups/$id'));
  Future<Json> createGroup(Json body) async =>
      _m(await _dio.post<dynamic>('/me/studio/groups', data: body));
  Future<Json> patchGroup(String id, Json body) async =>
      _m(await _dio.patch<dynamic>('/me/studio/groups/$id', data: body));

  Future<List<Json>> products() async =>
      _l(await _dio.get<dynamic>('/me/studio/products'));

  /// The group as it should be: products left out of it go.
  Future<void> saveProductGroup(Json body) async =>
      _dio.put<dynamic>('/me/studio/products/group', data: body);

  /// A picture as a `data:` URL. Answers with where it is now.
  Future<String> sendProductPhoto(String dataUrl) async => _m(
    await _dio.post<dynamic>(
      '/me/studio/products/photo',
      data: {'dataUrl': dataUrl},
    ),
  ).s('url');
  Future<void> patchProduct(String id, Json body) async =>
      _dio.patch<dynamic>('/me/studio/products/$id', data: body);
  Future<void> removeProduct(String id) async =>
      _dio.delete<dynamic>('/me/studio/products/$id');

  Future<List<Json>> offers() async =>
      _l(await _dio.get<dynamic>('/me/studio/offers'));
  Future<void> decideOffer(String id, bool accept) async => _dio.post<dynamic>(
    '/me/studio/offers/$id/${accept ? 'accept' : 'decline'}',
  );

  Future<Json> layout() async =>
      _m(await _dio.get<dynamic>('/me/studio/storefront'));
  Future<Json> saveLayout(Json body) async =>
      _m(await _dio.put<dynamic>('/me/studio/storefront', data: body));

  Future<List<Json>> orders(String kind) async => _l(
    await _dio.get<dynamic>(
      '/me/creator/orders',
      queryParameters: {'kind': kind},
    ),
  );

  // Short videos that open a trip.
  Future<List<Json>> videos() async =>
      _l(await _dio.get<dynamic>('/me/studio/videos'));
  Future<Json> addVideo(Json body) async =>
      _m(await _dio.post<dynamic>('/me/studio/videos', data: body));
  Future<void> patchVideo(String id, Json body) async =>
      _dio.patch<dynamic>('/me/studio/videos/$id', data: body);
  Future<void> removeVideo(String id) async =>
      _dio.delete<dynamic>('/me/studio/videos/$id');

  /// Sends the file piece by piece, so a video never sits in memory whole.
  Future<String> sendVideo(
    XFile file, {
    void Function(double done)? onProgress,
  }) async {
    final size = await file.length();
    final sent = await _dio.post<dynamic>(
      '/me/studio/videos/file',
      data: file.openRead(),
      options: Options(
        headers: {Headers.contentLengthHeader: size},
        contentType: 'video/mp4',
        sendTimeout: const Duration(minutes: 10),
        receiveTimeout: const Duration(minutes: 1),
      ),
      onSendProgress: (done, _) =>
          onProgress?.call(size == 0 ? 0 : done / size),
    );
    return _m(sent).s('url');
  }

  /// The picture shown until the video plays.
  Future<String> sendPoster(Uint8List jpeg) async => _m(
    await _dio.post<dynamic>(
      '/media',
      data: {'dataUrl': 'data:image/jpeg;base64,${base64Encode(jpeg)}'},
    ),
  ).s('url');

  // Setup, services and call hours.
  Future<Json> setup() async => _m(await _dio.get<dynamic>('/me/studio/setup'));
  Future<void> patchSettings(Json body) async =>
      _dio.patch<dynamic>('/me/creator/settings', data: body);
  Future<List<Json>> services() async =>
      _l(await _dio.get<dynamic>('/me/services'));
  Future<void> putService(String kind, Json body) async =>
      _dio.put<dynamic>('/me/services/$kind', data: body);
  Future<Json> availability() async =>
      _m(await _dio.get<dynamic>('/me/availability'));
  Future<Json> putAvailability(Json body) async =>
      _m(await _dio.put<dynamic>('/me/availability', data: body));
  Future<Json> addBlock(Json body) async =>
      _m(await _dio.post<dynamic>('/me/availability/blocks', data: body));
  Future<void> removeBlock(String id) async =>
      _dio.delete<dynamic>('/me/availability/blocks/$id');
}

/// Small typed reads over a JSON map.
extension J on Json {
  String s(String k) =>
      this[k] is String ? this[k] as String : (this[k]?.toString() ?? '');
  int i(String k) => this[k] is num
      ? (this[k] as num).toInt()
      : int.tryParse('${this[k]}') ?? 0;
  double d(String k) => this[k] is num
      ? (this[k] as num).toDouble()
      : double.tryParse('${this[k]}') ?? 0;
  bool b(String k) => this[k] == true;
  Json m(String k) => this[k] is Map
      ? (this[k] as Map).cast<String, dynamic>()
      : <String, dynamic>{};
  List<Json> l(String k) => this[k] is List
      ? (this[k] as List)
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList()
      : const [];
  List<String> strs(String k) =>
      this[k] is List ? (this[k] as List).map((e) => '$e').toList() : const [];
}
