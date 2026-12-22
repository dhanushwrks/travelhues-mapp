import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
final studioPresetsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => ref.watch(studioApiProvider).presets(),
);
final studioCatalogProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, place) => ref.watch(studioApiProvider).catalog(place),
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
final studioInboxProvider = FutureProvider.autoDispose
    .family<List<Json>, String>(
      (ref, kind) => ref.watch(studioApiProvider).orders(kind),
    );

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
  Future<List<Json>> presets() async =>
      _l(await _dio.get<dynamic>('/me/studio/builder/presets'));
  Future<Json> preset(String name) async => _m(
    await _dio.get<dynamic>(
      '/me/studio/builder/presets/${Uri.encodeComponent(name)}',
    ),
  );
  Future<Json> catalog(String place) async => _m(
    await _dio.get<dynamic>(
      '/me/studio/builder/catalog',
      queryParameters: {'place': place},
    ),
  );

  Future<List<Json>> trips() async =>
      _l(await _dio.get<dynamic>('/me/studio/trips'));
  Future<Json> trip(String id) async =>
      _m(await _dio.get<dynamic>('/me/studio/trips/$id'));
  Future<Json> createTrip(Json body) async =>
      _m(await _dio.post<dynamic>('/me/studio/trips', data: body));
  Future<Json> patchTrip(String id, Json body) async =>
      _m(await _dio.patch<dynamic>('/me/studio/trips/$id', data: body));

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
  Future<List<Json>> addProduct(Json body) async =>
      _l(await _dio.post<dynamic>('/me/studio/products', data: body));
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
