import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'planner_models.dart';

final plannerRepositoryProvider = Provider<PlannerRepository>(
  (ref) => PlannerRepository(ref.watch(dioProvider)),
);

typedef CatalogQuery = ({String country, String source, String mood, String q});

final catalogProvider = FutureProvider.autoDispose
    .family<List<TripCard>, CatalogQuery>(
      (ref, query) => ref.watch(plannerRepositoryProvider).catalog(query),
    );

final destinationsProvider = FutureProvider<List<DestinationPreset>>(
  (ref) => ref.watch(plannerRepositoryProvider).destinations(),
);

final templateProvider = FutureProvider.autoDispose
    .family<TemplateDetail, String>(
      (ref, id) => ref.watch(plannerRepositoryProvider).template(id),
    );

final myPlansProvider = FutureProvider.autoDispose<List<PlanSummary>>(
  (ref) => ref.watch(plannerRepositoryProvider).myPlans(),
);

final dayOffersProvider = FutureProvider.autoDispose
    .family<DayOffers, ({String planId, int day})>(
      (ref, key) =>
          ref.watch(plannerRepositoryProvider).dayOffers(key.planId, key.day),
    );

/// The open plan. Mutations return the whole plan, which replaces the state.
final planProvider = AsyncNotifierProvider.autoDispose
    .family<PlanController, PlanView, String>(PlanController.new);

class PlanController extends AsyncNotifier<PlanView> {
  PlanController(this.id);
  final String id;

  PlannerRepository get _repo => ref.read(plannerRepositoryProvider);

  @override
  Future<PlanView> build() => _repo.plan(id);

  Future<void> _apply(Future<PlanView> Function() call) async {
    final next = await call();
    state = AsyncData(next);
    ref.invalidate(myPlansProvider);
  }

  Future<void> setNights(String stopId, int nights) =>
      _apply(() => _repo.setNights(id, stopId, nights));
  Future<void> addItem(Map<String, dynamic> body) =>
      _apply(() => _repo.addItem(id, body));
  Future<void> setBooking(
    String itemId,
    String booking, {
    String partner = '',
    String confirmation = '',
  }) => _apply(
    () => _repo.patchItem(id, itemId, {
      'booking': booking,
      if (partner.isNotEmpty) 'partner': partner,
      if (confirmation.isNotEmpty) 'confirmation': confirmation,
    }),
  );
  Future<void> removeItem(String itemId) =>
      _apply(() => _repo.removeItem(id, itemId));
  Future<void> setCheck(String checkId, bool done) =>
      _apply(() => _repo.setCheck(id, checkId, done));
  Future<void> patchItem(String itemId, Map<String, dynamic> body) =>
      _apply(() => _repo.patchItem(id, itemId, body));
  Future<void> addFile(String itemId, String fileName, String dataUrl) =>
      _apply(() => _repo.addFile(id, itemId, fileName, dataUrl));
  Future<void> removeFile(String itemId, String fileId) =>
      _apply(() => _repo.removeFile(id, itemId, fileId));
}

/// Visa and entry rules; passport defaults to the signed-in traveler's country.
final entryProvider = FutureProvider.autoDispose.family<EntryInfo, String>(
  (ref, destination) => ref.watch(plannerRepositoryProvider).entry(destination),
);

class PlannerRepository {
  PlannerRepository(this._dio);
  final Dio _dio;

  Map<String, dynamic> _map(Response<dynamic> r) =>
      (r.data as Map).cast<String, dynamic>();
  List<Map<String, dynamic>> _list(Response<dynamic> r) => (r.data as List)
      .whereType<Map>()
      .map((e) => e.cast<String, dynamic>())
      .toList();

  Future<List<TripCard>> catalog(CatalogQuery q) async {
    final r = await _dio.get<dynamic>(
      '/planner/catalog',
      queryParameters: {
        if (q.country.isNotEmpty) 'country': q.country,
        if (q.source.isNotEmpty) 'source': q.source,
        if (q.mood.isNotEmpty) 'mood': q.mood,
        if (q.q.isNotEmpty) 'q': q.q,
      },
    );
    return _list(r).map(TripCard.fromJson).toList();
  }

  Future<List<DestinationPreset>> destinations() async =>
      _list(await _dio.get<dynamic>('/planner/destinations'))
          .map(DestinationPreset.fromJson)
          .toList();

  Future<TemplateDetail> template(String id) async => TemplateDetail.fromJson(
    _map(await _dio.get<dynamic>('/planner/templates/$id')),
  );

  Future<TemplateDetail> unlock(String id) async => TemplateDetail.fromJson(
    _map(await _dio.post<dynamic>('/planner/templates/$id/unlock')),
  );

  Future<Draft> draft(Answers answers, {List<int>? nights}) async =>
      Draft.fromJson(
        _map(
          await _dio.post<dynamic>(
            '/planner/drafts',
            data: {'answers': answers.toJson(), 'nights': ?nights},
          ),
        ),
      );

  Future<List<PlanSummary>> myPlans() async =>
      _list(await _dio.get<dynamic>('/me/plans'))
          .map(PlanSummary.fromJson)
          .toList();

  Future<PlanView> create({
    required Answers answers,
    required String mode,
    String? templateId,
    List<int>? nights,
    String? flights,
    List<int> attachedStays = const [],
  }) async => PlanView.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/plans',
        data: {
          'answers': answers.toJson(),
          'mode': mode,
          'templateId': ?templateId,
          'nights': ?nights,
          'flights': ?flights,
          'attachedStays': attachedStays,
        },
      ),
    ),
  );

  Future<PlanView> plan(String id) async =>
      PlanView.fromJson(_map(await _dio.get<dynamic>('/plans/$id')));

  Future<void> deletePlan(String id) async =>
      _dio.delete<dynamic>('/plans/$id');

  Future<PlanView> setNights(String id, String stopId, int nights) async =>
      PlanView.fromJson(
        _map(
          await _dio.patch<dynamic>(
            '/plans/$id/stops/$stopId',
            data: {'nights': nights},
          ),
        ),
      );

  Future<PlanView> addItem(String id, Map<String, dynamic> body) async =>
      PlanView.fromJson(
        _map(await _dio.post<dynamic>('/plans/$id/items', data: body)),
      );

  Future<PlanView> patchItem(
    String id,
    String itemId,
    Map<String, dynamic> body,
  ) async => PlanView.fromJson(
    _map(await _dio.patch<dynamic>('/plans/$id/items/$itemId', data: body)),
  );

  Future<PlanView> removeItem(String id, String itemId) async =>
      PlanView.fromJson(
        _map(await _dio.delete<dynamic>('/plans/$id/items/$itemId')),
      );

  Future<List<Quote>> quotes(String id, String itemId) async {
    final m = _map(await _dio.get<dynamic>('/plans/$id/items/$itemId/quotes'));
    return (m['quotes'] as List)
        .whereType<Map>()
        .map(
          (q) => Quote(
            partner: '${q['partner']}',
            note: '${q['note']}',
            price: (q['price'] as num).toDouble(),
          ),
        )
        .toList();
  }

  Future<DayOffers> dayOffers(String id, int day) async => DayOffers.fromJson(
    _map(await _dio.get<dynamic>('/plans/$id/days/$day/offers')),
  );

  Future<PlanView> setCheck(String id, String checkId, bool done) async =>
      PlanView.fromJson(
        _map(
          await _dio.patch<dynamic>(
            '/plans/$id/checks/$checkId',
            data: {'done': done},
          ),
        ),
      );

  Future<EntryInfo> entry(String destination, {String? passport}) async =>
      EntryInfo.fromJson(
        _map(
          await _dio.get<dynamic>(
            '/planner/entry',
            queryParameters: {
              'destination': destination,
              'passport': ?passport,
            },
          ),
        ),
      );

  Future<PlaceSearchResult> searchPlaces(String id, int day, String q) async =>
      PlaceSearchResult.fromJson(
        _map(
          await _dio.get<dynamic>(
            '/plans/$id/places',
            queryParameters: {'day': day, 'q': q},
          ),
        ),
      );

  Future<PlanView> addFile(
    String id,
    String itemId,
    String fileName,
    String dataUrl,
  ) async => PlanView.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/plans/$id/items/$itemId/files',
        data: {'fileName': fileName, 'dataUrl': dataUrl},
        options: Options(
          sendTimeout: const Duration(minutes: 2),
          receiveTimeout: const Duration(minutes: 2),
        ),
      ),
    ),
  );

  Future<PlanView> removeFile(String id, String itemId, String fileId) async =>
      PlanView.fromJson(
        _map(
          await _dio.delete<dynamic>('/plans/$id/items/$itemId/files/$fileId'),
        ),
      );

  /// A short-lived link that opens without a token; relative to the API base.
  Future<String> fileLink(String id, String fileId) async =>
      _s(_map(await _dio.get<dynamic>('/plans/$id/files/$fileId/link'))['url']);
}

String _s(Object? v) => v is String ? v : '';
