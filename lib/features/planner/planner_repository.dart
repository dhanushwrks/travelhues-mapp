import 'dart:async';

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

/// Things to do in a country, each with where to book it.
final thingsProvider = FutureProvider.autoDispose
    .family<List<ThingToDo>, String>(
      (ref, country) =>
          ref.watch(plannerRepositoryProvider).thingsToDo(country),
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

  /// Counts writes, so a quiet refresh never replaces something newer.
  int _writes = 0;

  Future<void> _apply(Future<PlanView> Function() call) async {
    _writes++;
    try {
      final next = await call();
      if (!ref.mounted) return;
      state = AsyncData(next);
      ref.invalidate(myPlansProvider);
    } finally {
      _writes++;
    }
  }

  /// Fetches what to expect at a place that has no guide yet. Quiet: the rest
  /// of the page works without it.
  Future<void> loadGuide(String itemId) async {
    final at = _writes;
    try {
      final next = await _repo.itemGuide(id, itemId);
      if (ref.mounted && at == _writes) state = AsyncData(next);
    } catch (_) {
      // Asked again the next time it is opened.
    }
  }

  /// Picks up what a partner changed, without a loading state or an error.
  Future<void> refreshQuietly() async {
    final at = _writes;
    try {
      final next = await _repo.plan(id);
      if (ref.mounted && at == _writes) state = AsyncData(next);
    } catch (_) {
      // The next refresh tries again.
    }
  }

  /// Shows the new order at once, and the old one again if it does not save.
  Future<void> reorder(int day, List<PlanItem> items, String moved) async {
    final before = state.asData?.value;
    if (before == null) return;
    state = AsyncData(before.withOrder(day, items));
    try {
      await _apply(
        () => _repo.setOrder(id, day, [for (final i in items) i.id], moved),
      );
    } catch (_) {
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }

  /// Applies the assistant's changes; returns the token that undoes them.
  Future<String> applyChanges(List<TripChange> changes) =>
      _undoable(() => _repo.applyChanges(id, changes));

  Future<String> saveFound(
    List<FoundBooking> bookings, {
    String startDate = '',
    ({String name, String dataUrl})? file,
  }) => _undoable(
    () => _repo.saveFound(id, bookings, startDate: startDate, file: file),
  );

  Future<String> _undoable(
    Future<({PlanView plan, String undo})> Function() call,
  ) async {
    var token = '';
    await _apply(() async {
      final done = await call();
      token = done.undo;
      return done.plan;
    });
    return token;
  }

  Future<void> undo(String token) => _apply(() => _repo.undo(id, token));

  Future<void> setInvite({bool? on, String? role, bool fresh = false}) =>
      _apply(() => _repo.setInvite(id, on: on, role: role, fresh: fresh));
  Future<void> setPerson(String userId, String role) =>
      _apply(() => _repo.setPerson(id, userId, role));
  Future<void> removePerson(String userId) =>
      _apply(() => _repo.removePerson(id, userId));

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
  Future<void> setRoute(List<Map<String, dynamic>> stops) =>
      _apply(() => _repo.setRoute(id, stops));
  Future<void> setDates(DateTime start) =>
      _apply(() => _repo.setDates(id, start));

  /// Adds several items; returns what could not be added.
  Future<List<String>> addItems(List<Map<String, dynamic>> items) async {
    final failed = <String>[];
    for (final body in items) {
      try {
        await addItem(body);
      } on DioException catch (e) {
        // One duplicate should not stop the rest; a lost connection should.
        if (e.response?.statusCode != 400) rethrow;
        failed.add('${body['title']}');
      }
    }
    return failed;
  }

  Future<void> patchItem(String itemId, Map<String, dynamic> body) =>
      _apply(() => _repo.patchItem(id, itemId, body));
  Future<void> addFile(String itemId, String fileName, String dataUrl) =>
      _apply(() => _repo.addFile(id, itemId, fileName, dataUrl));
  Future<void> removeFile(String itemId, String fileId) =>
      _apply(() => _repo.removeFile(id, itemId, fileId));
}

/// Kept for the session: the same places are asked for from several screens.
final nearbyProvider = FutureProvider.family<NearbyPlaces, NearbyAsk>(
  (ref, ask) => ref.watch(plannerRepositoryProvider).nearby(ask),
  retry: (_, _) => null,
);

/// Not kept for long: these are today's prices.
final dealsProvider = FutureProvider.autoDispose.family<Deals, NearbyAsk>((
  ref,
  ask,
) async {
  final found = await ref.watch(plannerRepositoryProvider).deals(ask);
  final keep = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 10), keep.close);
  ref.onDispose(timer.cancel);
  return found;
}, retry: (_, _) => null);

/// Google's side of a place. Read again after a while and never saved.
final placeGoogleProvider = FutureProvider.autoDispose
    .family<GooglePlace?, PlaceAsk>((ref, ask) async {
      final found = await ref
          .watch(plannerRepositoryProvider)
          .placeDetails(ask);
      final keep = ref.keepAlive();
      final timer = Timer(const Duration(minutes: 10), keep.close);
      ref.onDispose(timer.cancel);
      return found;
    }, retry: (_, _) => null);

/// Our guide, for a place that is not on a trip yet.
final placeGuideProvider = FutureProvider.family<PlaceGuide?, PlaceAsk>(
  (ref, ask) => ref.watch(plannerRepositoryProvider).placeGuide(ask),
  retry: (_, _) => null,
);

/// How many questions are left today.
final aiAllowanceProvider = FutureProvider.autoDispose<AiAllowance>(
  (ref) => ref.watch(plannerRepositoryProvider).aiAllowance(),
  retry: (_, _) => null,
);

final referralsProvider = FutureProvider.autoDispose<Referrals>(
  (ref) => ref.watch(plannerRepositoryProvider).referrals(),
  retry: (_, _) => null,
);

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

  Future<List<ThingToDo>> thingsToDo(String country) async => [
    for (final m
        in (_map(
                  await _dio.get<dynamic>(
                    '/planner/activities',
                    queryParameters: {'destination': country},
                  ),
                )['items']
                as List? ??
            const []))
      ThingToDo.fromJson((m as Map).cast<String, dynamic>()),
  ];

  Future<TemplateDetail> template(String id) async => TemplateDetail.fromJson(
    _map(await _dio.get<dynamic>('/planner/templates/$id')),
  );

  Future<TemplateDetail> unlock(String id) async => TemplateDetail.fromJson(
    _map(await _dio.post<dynamic>('/planner/templates/$id/unlock')),
  );

  /// The agent can take most of a minute when it is busy.
  static final _slow = Options(receiveTimeout: const Duration(seconds: 90));

  Future<List<TripArea>> areas(String destination) async {
    final m = _map(
      await _dio.get<dynamic>(
        '/planner/areas',
        queryParameters: {'destination': destination},
      ),
    );
    return (m['areas'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => TripArea.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  /// A new itinerary, or [current] with one [change] made to it.
  Future<Draft> draft(
    Answers answers, {
    Draft? current,
    String change = '',
  }) async => Draft.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/planner/drafts',
        data: {
          'answers': answers.toJson(),
          if (current != null && change.isNotEmpty) ...{
            'change': change,
            'previous': [
              for (final d in current.days)
                {
                  'place': d.place,
                  'items': [for (final i in d.items) i.title],
                },
            ],
          },
        },
        options: _slow,
      ),
    ),
  );

  /// Fills in the trip questions from one sentence.
  Future<TripWish> wish(String text) async => TripWish(
    (_map(
              await _dio.post<dynamic>('/planner/wish', data: {'text': text}),
            )['wish']
            as Map)
        .cast<String, dynamic>(),
  );

  /// An answer about the trip, with the changes it proposes.
  Future<({String answer, List<TripChange> changes})> ask(
    String id,
    String message, {
    List<({bool me, String text})> history = const [],
    int day = 0,
  }) async {
    final m = _map(
      await _dio.post<dynamic>(
        '/plans/$id/ask',
        data: {
          'message': message,
          'history': [
            for (final h in history) {'me': h.me, 'text': h.text},
          ],
          if (day > 0) 'day': day,
        },
        options: _slow,
      ),
    );
    return (
      answer: _s(m['answer']),
      changes: [
        for (final c in (m['changes'] as List? ?? const []).whereType<Map>())
          TripChange.fromJson(c.cast<String, dynamic>()),
      ],
    );
  }

  ({PlanView plan, String undo}) _done(Response<dynamic> r) {
    final m = _map(r);
    return (plan: PlanView.fromJson(m), undo: _s(m['undo']));
  }

  Future<({PlanView plan, String undo})> applyChanges(
    String id,
    List<TripChange> changes,
  ) async => _done(
    await _dio.post<dynamic>(
      '/plans/$id/changes',
      data: {
        'changes': [for (final c in changes) c.body],
      },
      options: _slow,
    ),
  );

  Future<PlanView> undo(String id, String token) async => PlanView.fromJson(
    _map(await _dio.post<dynamic>('/plans/$id/undo', data: {'token': token})),
  );

  static final _upload = _slow.copyWith(
    sendTimeout: const Duration(minutes: 2),
  );

  /// Reads any confirmation: what was booked, and on which day it belongs.
  Future<ReadBookings> readBookings(
    String id, {
    String text = '',
    String? dataUrl,
  }) async => ReadBookings.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/plans/$id/read-bookings',
        data: {'text': text, 'dataUrl': ?dataUrl},
        options: _upload,
      ),
    ),
  );

  Future<({PlanView plan, String undo})> saveFound(
    String id,
    List<FoundBooking> bookings, {
    String startDate = '',
    ({String name, String dataUrl})? file,
  }) async => _done(
    await _dio.post<dynamic>(
      '/plans/$id/bookings',
      data: {
        'bookings': [for (final b in bookings) b.toJson()],
        if (startDate.isNotEmpty) 'startDate': startDate,
        if (file != null)
          'file': {'fileName': file.name, 'dataUrl': file.dataUrl},
      },
      options: _upload,
    ),
  );

  Future<PlanView> setOrder(
    String id,
    int day,
    List<String> ids,
    String moved,
  ) async => PlanView.fromJson(
    _map(
      await _dio.put<dynamic>(
        '/plans/$id/days/$day/order',
        data: {'ids': ids, 'moved': moved},
      ),
    ),
  );

  Future<PlanView> setInvite(
    String id, {
    bool? on,
    String? role,
    bool fresh = false,
  }) async => PlanView.fromJson(
    _map(
      await _dio.put<dynamic>(
        '/plans/$id/invite',
        data: {'on': ?on, 'role': ?role, if (fresh) 'fresh': true},
      ),
    ),
  );

  Future<PlanView> setPerson(String id, String userId, String role) async =>
      PlanView.fromJson(
        _map(
          await _dio.patch<dynamic>(
            '/plans/$id/people/$userId',
            data: {'role': role},
          ),
        ),
      );

  Future<PlanView> removePerson(String id, String userId) async =>
      PlanView.fromJson(
        _map(await _dio.delete<dynamic>('/plans/$id/people/$userId')),
      );

  /// A partner takes themself off the trip; there is no plan to show after.
  Future<void> leave(String id, String userId) async =>
      _dio.delete<dynamic>('/plans/$id/people/$userId');

  Future<TripInvite> invite(String code) async => TripInvite.fromJson(
    _map(await _dio.get<dynamic>('/plan-invites/${Uri.encodeComponent(code)}')),
  );

  /// Returns the plan id.
  Future<String> join(String code) async => _s(
    _map(
      await _dio.post<dynamic>(
        '/plan-invites/${Uri.encodeComponent(code)}/join',
      ),
    )['planId'],
  );

  Future<ReadBooking> readBooking(
    String kind, {
    String text = '',
    String? dataUrl,
  }) async => ReadBooking.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/planner/read-booking',
        data: {'kind': kind, 'text': text, 'dataUrl': ?dataUrl},
        options: _slow.copyWith(sendTimeout: const Duration(minutes: 1)),
      ),
    ),
  );

  Future<FlightSearch> flightSearch(Answers answers, String from) async =>
      FlightSearch.fromJson(
        _map(
          await _dio.post<dynamic>(
            '/planner/flight-options',
            data: {'answers': answers.toJson(), 'from': from},
          ),
        ),
      );

  Future<List<BookingLink>> stayLinks(
    Answers answers,
    String place,
    int day,
    int nights,
  ) async {
    final checkIn = answers.dateOf(day);
    final m = _map(
      await _dio.post<dynamic>(
        '/planner/stay-options',
        data: {
          'answers': answers.toJson(),
          'place': place,
          'nights': nights,
          if (checkIn != null) 'checkIn': ymd(checkIn),
        },
      ),
    );
    return BookingLink.list(m['links']);
  }

  /// Place search without a plan.
  Future<PlaceSearchResult> searchAround(
    String destination,
    String place,
    String q,
  ) async => PlaceSearchResult.fromJson(
    _map(
      await _dio.get<dynamic>(
        '/planner/search',
        queryParameters: {'destination': destination, 'place': place, 'q': q},
      ),
    ),
  );

  Future<({bool fromAi, List<DraftItem> ideas})> dayIdeas(
    String id,
    int day,
    String ask,
  ) async {
    final m = _map(
      await _dio.post<dynamic>(
        '/plans/$id/days/$day/ideas',
        data: {'ask': ask},
        options: _slow,
      ),
    );
    return (
      fromAi: m['source'] == 'ai',
      ideas: (m['ideas'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => DraftItem.fromJson(e.cast<String, dynamic>()))
          .toList(),
    );
  }

  Future<List<CommuteGroup>> commutes(String id, int day) async {
    final m = _map(await _dio.get<dynamic>('/plans/$id/days/$day/commutes'));
    return (m['groups'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => CommuteGroup.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<PlanView> setRoute(
    String id,
    List<Map<String, dynamic>> stops,
  ) async => PlanView.fromJson(
    _map(await _dio.put<dynamic>('/plans/$id/route', data: {'stops': stops})),
  );

  Future<PlanView> setDates(String id, DateTime start) async =>
      PlanView.fromJson(
        _map(
          await _dio.put<dynamic>(
            '/plans/$id/dates',
            data: {'startDate': ymd(start)},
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
    List<RouteStop>? route,
    List<Map<String, dynamic>>? items,
  }) async => PlanView.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/plans',
        data: {
          'answers': answers.toJson(),
          'mode': mode,
          'templateId': ?templateId,
          if (route != null)
            'route': [
              for (final s in route) {'place': s.place, 'nights': s.nights},
            ],
          'items': ?items,
        },
        options: _slow,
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

  /// Similar stays or more to do around what is on screen.
  Future<NearbyPlaces> nearby(NearbyAsk ask) async => NearbyPlaces.fromJson(
    _map(await _dio.post<dynamic>('/planner/nearby', data: ask.toJson())),
  );

  Future<Deals> deals(NearbyAsk ask) async => Deals.fromJson(
    _map(await _dio.post<dynamic>('/planner/deals', data: ask.toJson())),
  );

  Future<GooglePlace?> placeDetails(PlaceAsk ask) async => GooglePlace.maybe(
    _map(
      await _dio.post<dynamic>('/planner/place', data: ask.toJson()),
    )['google'],
  );

  Future<PlaceGuide?> placeGuide(PlaceAsk ask) async => PlaceGuide.maybe(
    _map(
      await _dio.post<dynamic>('/planner/place-guide', data: ask.toJson()),
    )['guide'],
  );

  /// Writes the guide of something on the trip, if it has none.
  Future<PlanView> itemGuide(String id, String itemId) async =>
      PlanView.fromJson(
        _map(await _dio.post<dynamic>('/plans/$id/items/$itemId/guide')),
      );

  Future<AiAllowance> aiAllowance() async => AiAllowance.fromJson(
    _map(await _dio.get<dynamic>('/planner/ai-allowance')),
  );

  Future<Referrals> referrals() async =>
      Referrals.fromJson(_map(await _dio.get<dynamic>('/me/referrals')));

  Future<void> refer(Map<String, dynamic> body) =>
      _dio.post<dynamic>('/me/referrals', data: body);

  /// The address of a partner's page for this search. The API counts the tap.
  Future<String> partnerUrl(
    BookingLink link, {
    required String surface,
    String tripId = '',
    String itemId = '',
  }) async => _s(
    _map(
      await _dio.post<dynamic>(
        '/bookings/redirect',
        data: {
          ...link.go,
          'surface': surface,
          if (tripId.isNotEmpty) 'tripId': tripId,
          if (itemId.isNotEmpty) 'itemId': itemId,
        },
      ),
    )['url'],
  );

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
