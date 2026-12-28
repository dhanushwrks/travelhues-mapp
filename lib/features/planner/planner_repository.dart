import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/private_box.dart';
import '../discover/smart_search.dart';
import '../india/india_models.dart';
import '../places/place_page_models.dart';
import 'month_guide_models.dart';
import 'planner_models.dart';
import 'pro.dart' show ProView;
import 'trip_mode.dart' show clockProvider;
import 'trip_offline.dart';
import 'trip_photos.dart' show Journal;
import 'trip_reminders.dart';
import 'trip_weather.dart';

final plannerRepositoryProvider = Provider<PlannerRepository>(
  (ref) => PlannerRepository(
    ref.watch(dioProvider),
    copies: ref.watch(privateBoxProvider),
    onAnswer: (came) {
      if (!ref.mounted) return;
      final offline = ref.read(offlineProvider.notifier);
      came ? offline.back() : offline.lost();
    },
  ),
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

final myPlansProvider = FutureProvider.autoDispose<List<PlanSummary>>((
  ref,
) async {
  // Back online: what is on the page may be the old copy.
  ref.listen(offlineProvider, (before, now) {
    if (before == true && !now) ref.invalidateSelf();
  });
  final outbox = ref.read(tripOutboxProvider.notifier);
  final plans = await ref.watch(plannerRepositoryProvider).myPlans();
  await outbox.ready;
  final waiting = outbox.waiting;
  return _pastLast([
    for (final p in plans)
      p.raw.isEmpty
          ? p
          : PlanSummary.fromJson(withWaiting(p.raw, p.id, waiting)),
  ]);
});

/// Trips to come in the order they came, then the past ones, latest first. So
/// the first trip of the list is never one that is over while another is not.
List<PlanSummary> _pastLast(List<PlanSummary> plans) => [
  ...plans.where((p) => !p.isPast()),
  ...plans.where((p) => p.isPast()).toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate)),
];

final dayOffersProvider = FutureProvider.autoDispose
    .family<DayOffers, ({String planId, int day})>(
      (ref, key) =>
          ref.watch(plannerRepositoryProvider).dayOffers(key.planId, key.day),
    );

/// Creators' trips this person bought or had made for them.
final boughtTripsProvider = FutureProvider.autoDispose<List<TripCard>>(
  (ref) => ref.watch(plannerRepositoryProvider).boughtTrips(),
);

/// The open plan. Mutations return the whole plan, which replaces the state.
final planProvider = AsyncNotifierProvider.autoDispose
    .family<PlanController, PlanView, String>(PlanController.new);

class PlanController extends AsyncNotifier<PlanView> {
  PlanController(this.id);
  final String id;

  PlannerRepository get _repo => ref.read(plannerRepositoryProvider);

  @override
  Future<PlanView> build() async {
    listenSelf((_, now) {
      if (now.asData?.value case final plan?) {
        unawaited(ref.read(remindersProvider.notifier).follow(plan));
      }
    });
    // Back online: what others changed meanwhile.
    ref.listen(offlineProvider, (before, now) {
      if (before == true && !now) refreshQuietly();
    });
    final outbox = _outbox;
    final plan = await _repo.plan(id);
    await outbox.ready;
    return ref.mounted ? _withWaiting(plan) : plan;
  }

  TripOutbox get _outbox => ref.read(tripOutboxProvider.notifier);

  PlanView _withWaiting(PlanView plan) => plan.raw.isEmpty || !_outbox.has(id)
      ? plan
      : PlanView.fromJson(
          withWaiting(plan.raw, id, ref.read(tripOutboxProvider)),
        );

  /// What the server says now, with what it does not know yet.
  void show(PlanView plan) {
    if (!ref.mounted) return;
    if (plan.raw.isNotEmpty) _repo.keepCopy(id, plan.raw);
    state = AsyncData(_withWaiting(plan));
  }

  /// Sends it, or keeps it on the phone until there is a connection. The page
  /// shows it either way.
  Future<void> _change(TripChangeLater change) async {
    final outbox = _outbox;
    final offline = ref.read(offlineProvider.notifier);
    await outbox.ready;
    // In line behind what was done before it.
    if (!outbox.has(id) && !ref.read(offlineProvider)) {
      try {
        return await _apply(() => change.send(_repo).timeout(changePatience));
      } catch (e) {
        if (!isOffline(e)) rethrow;
      }
      offline.lost();
    }
    await outbox.add(change);
    if (!ref.mounted) return;
    if (!ref.read(offlineProvider)) unawaited(offline.send());
    _writes++;
    if (state.asData?.value case final now? when now.raw.isNotEmpty) {
      final raw = withWaiting(now.raw, id, [change]);
      state = AsyncData(PlanView.fromJson(raw));
    }
    ref.invalidate(myPlansProvider);
  }

  DateTime get _now => ref.read(clockProvider)();

  /// Counts writes, so a quiet refresh never replaces something newer.
  int _writes = 0;

  Future<void> _apply(Future<PlanView> Function() call) async {
    _writes++;
    try {
      final next = await call();
      if (!ref.mounted) return;
      show(next);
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
      if (ref.mounted && at == _writes) show(next);
    } catch (_) {
      // Asked again the next time it is opened.
    }
  }

  /// Picks up what a partner changed, without a loading state or an error.
  Future<void> refreshQuietly() async {
    final at = _writes;
    try {
      final next = await _repo.plan(id);
      if (ref.mounted && at == _writes) state = AsyncData(_withWaiting(next));
    } catch (_) {
      // The next refresh tries again.
    }
  }

  /// Puts an item at position [at] of a day, its own or another. The page shows
  /// it at once, and takes it back if it does not save.
  Future<void> move(String itemId, int day, int at) async {
    final before = state.asData?.value;
    final from = before?.days
        .where((d) => d.items.any((i) => i.id == itemId))
        .firstOrNull;
    final to = before?.days.where((d) => d.n == day).firstOrNull;
    if (before == null || from == null || to == null) return;
    final item = from.items.firstWhere((i) => i.id == itemId);
    final rest = [
      for (final i in to.items)
        if (i.id != itemId) i,
    ];
    rest.insert(at.clamp(0, rest.length), item);
    state = AsyncData(
      before.withItems({
        from.n: [
          for (final i in from.items)
            if (i.id != itemId) i,
        ],
        day: rest,
      }),
    );
    try {
      await _apply(
        () => _repo.setOrder(id, day, [for (final i in rest) i.id], itemId),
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
  Future<List<EmailInvite>> inviteByEmail(
    List<String> emails,
    String role,
  ) async {
    var results = const <EmailInvite>[];
    await _apply(() async {
      final done = await _repo.inviteByEmail(id, emails, role);
      results = done.results;
      return done.plan;
    });
    return results;
  }

  Future<void> setPerson(String userId, String role) =>
      _apply(() => _repo.setPerson(id, userId, role));
  Future<void> removePerson(String userId) =>
      _apply(() => _repo.removePerson(id, userId));

  Future<void> setNights(String stopId, int nights) =>
      setStop(stopId, {'nights': nights});

  /// The nights of a stop, travelling there overnight, or landing early.
  Future<void> setStop(String stopId, Map<String, dynamic> body) =>
      _apply(() => _repo.setStop(id, stopId, body));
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

  /// How they get there (`there`) or back (`home`).
  Future<void> setJourney(String leg, String mode, {bool booked = false}) =>
      _apply(() => _repo.setJourney(id, leg, mode, booked: booked));

  // ── During the trip ──

  Future<void> start(bool on) => _change(TripChangeLater.start(id, on, _now));

  /// `visited`, `skipped`, or empty to clear it.
  Future<void> setVisit(String itemId, String state) =>
      _change(TripChangeLater.visit(id, itemId, state));
  Future<void> closeDay(int day, Map<String, dynamic> body) =>
      _change(TripChangeLater.close(id, day, body, _now));
  Future<void> reopenDay(int day) => _change(TripChangeLater.reopen(id, day));

  /// An empty [title] goes back to the usual one.
  Future<void> nameDay(int day, String title) =>
      _apply(() => _repo.nameDay(id, day, title));

  /// An empty [title] calls the trip after its countries again.
  Future<void> rename(String title) => _apply(() => _repo.rename(id, title));

  /// Whether the way home takes the night, with a day to get home on.
  Future<void> setHomeNight(bool on) =>
      _apply(() => _repo.setHomeNight(id, on));
  Future<void> patchItem(String itemId, Map<String, dynamic> body) =>
      _apply(() => _repo.patchItem(id, itemId, body));

  /// [at] is `items/<id>` for a booking, or `checks/<key>` for a line of the
  /// before-you-go list.
  Future<void> addFile(String at, String fileName, String dataUrl) =>
      _apply(() => _repo.addFile(id, at, fileName, dataUrl));
  Future<void> removeFile(String at, String fileId) =>
      _apply(() => _repo.removeFile(id, at, fileId));
  Future<void> addLink(String at, String url, String label) =>
      _apply(() => _repo.addLink(id, at, url, label));
  Future<void> removeLink(String at, String linkId) =>
      _apply(() => _repo.removeLink(id, at, linkId));

  /// Settles a line one way, such as "airport"; empty opens it again.
  Future<void> chooseCheck(String checkId, String choice) =>
      _apply(() => _repo.chooseCheck(id, checkId, choice));

  /// Which of your own travellers go on this trip.
  Future<void> setTravelers(List<String> ids) =>
      _apply(() => _repo.setTravelers(id, ids));
}

/// Your packing list for a trip. Every change gives back the whole list.
final packingProvider = AsyncNotifierProvider.autoDispose
    .family<PackingController, PackingList, String>(PackingController.new);

class PackingController extends AsyncNotifier<PackingList> {
  PackingController(this.planId);
  final String planId;

  PlannerRepository get _repo => ref.read(plannerRepositoryProvider);

  @override
  Future<PackingList> build() => _repo.packing(planId);

  /// Ticks still on their way. An answer that is older than the last tap
  /// must not undo it on screen.
  final _pending = <String, bool>{};

  void _show(PackingList next) {
    if (!ref.mounted) return;
    for (final e in _pending.entries) {
      next = next.ticked(e.key, e.value);
    }
    state = AsyncData(next);
  }

  /// Shows at once: packing is a lot of quick taps.
  Future<void> tick(String id, bool packed) async {
    final before = state.asData?.value;
    if (before == null) return;
    _pending[id] = packed;
    _show(before);
    try {
      final next = await _repo.editPacking(planId, id, {'packed': packed});
      if (_pending[id] == packed) _pending.remove(id);
      _show(next);
    } catch (_) {
      if (_pending[id] == packed) {
        _pending.remove(id);
        if (state.asData?.value case final now?) _show(now.ticked(id, !packed));
      }
      rethrow;
    }
  }

  Future<void> add(List<PackingIdea> things, {bool packed = false}) async =>
      _show(await _repo.addPacking(planId, things, packed: packed));
  Future<void> copy(String from) async =>
      _show(await _repo.copyPacking(planId, from));
  Future<void> edit(
    String id, {
    required String title,
    required String group,
  }) async => _show(
    await _repo.editPacking(planId, id, {'title': title, 'group': group}),
  );
  Future<void> remove(String id) async =>
      _show(await _repo.removePacking(planId, id));
  Future<void> unpack() async => _show(await _repo.unpack(planId));
}

/// The people you travel with, and when their passports run out.
final travelersProvider = FutureProvider.autoDispose<List<TravelerProfile>>(
  (ref) => ref.watch(plannerRepositoryProvider).travelers(),
);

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

/// One picture of a place for its card. Null: none, or no connection.
final placePhotoProvider = FutureProvider.autoDispose
    .family<PlacePhoto?, PlaceAsk>((ref, ask) async {
      if (ask.own.isNotEmpty) {
        return PlacePhoto(
          name: ask.own,
          link: ask.own,
          by: ask.by.isEmpty ? '' : 'Photo by ${ask.by}',
          from: '',
        );
      }
      final keep = ref.keepAlive();
      final timer = Timer(const Duration(minutes: 30), keep.close);
      ref.onDispose(timer.cancel);
      try {
        return await ref.watch(plannerRepositoryProvider).placePhoto(ask);
      } catch (_) {
        // Asked again the next time it is on screen.
        keep.close();
        rethrow;
      }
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
  PlannerRepository(this._dio, {this.copies, this.onAnswer});
  final Dio _dio;

  /// Trips on this phone, to read without a connection.
  final PrivateBox? copies;

  /// Tells whether the server could be reached.
  final void Function(bool came)? onAnswer;

  /// How long a page waits when there is a copy to show.
  static const _patience = Duration(seconds: 4);

  /// An answer that came after the copy was shown, for whoever asks again.
  final _late = <String, ({Object? json, DateTime at})>{};

  static const _plansPath = '/me/plans';

  /// What a row of the list has of a trip.
  static const _rowKeys = [
    'id', 'title', 'destination', 'countries', 'cover', 'mode', 'dateMode', //
    'month', 'startDate', 'endDate', 'nights', 'travellers', 'who', 'places',
    'dateRange', 'daysToGo', 'bookings', 'progress', 'share',
  ];

  /// Writes to the copy of the list, one after the other.
  Future<void> _listTurn = Future.value();
  void _onList(Future<void> Function(PrivateBox box) write) {
    final box = copies;
    if (box == null) return;
    _listTurn = _listTurn.then((_) => write(box)).catchError((_) {});
  }

  /// The list only comes from the server when a page shows it. A trip that was
  /// just made, changed or deleted goes in here, so the copy is right when the
  /// connection goes before that. [trip] is null when it is gone.
  void _listed(String planId, Map<String, dynamic>? trip) =>
      _onList((box) async {
        final rows = await box.readJson(_plansPath);
        // Never a list of one when there may be more.
        if (rows is! List) return;
        final at = rows.indexWhere((r) => r is Map && r['id'] == planId);
        if (at >= 0) rows.removeAt(at);
        if (trip != null) {
          final row = {
            for (final k in _rowKeys)
              if (trip.containsKey(k)) k: trip[k],
          };
          final start = _s(row['startDate']);
          final later = rows.indexWhere(
            (r) => r is Map && _s(r['startDate']).compareTo(start) > 0,
          );
          rows.insert(
            at >= 0
                ? at
                : start.isEmpty || later < 0
                ? rows.length
                : later,
            row,
          );
        }
        await box.writeJson(_plansPath, rows);
      });

  void _keep(String path, Object? json) {
    if (path == _plansPath) return _onList((box) => box.writeJson(path, json));
    unawaited(copies?.writeJson(path, json).catchError((_) {}));
    if (json is Map<String, dynamic> && path == '/plans/${json['id']}') {
      _listed('${json['id']}', json);
    }
  }

  /// The latest from the server, or the copy when that does not come.
  Future<Object?> _kept(String path) async {
    final came = _late.remove(path);
    if (came != null &&
        DateTime.now().difference(came.at) < const Duration(seconds: 2)) {
      return came.json;
    }
    final box = copies;
    if (box == null) return (await _dio.get<dynamic>(path)).data;
    var shown = false;
    final ask = _dio.get<dynamic>(path).then((r) {
      _keep(path, r.data);
      if (shown) _late[path] = (json: r.data, at: DateTime.now());
      onAnswer?.call(true);
      return r.data as Object?;
    });
    // It can fail while the copy is still being read, or after it was shown.
    ask.ignore();
    try {
      if (path == _plansPath) await _listTurn;
      final copy = await box.readJson(path);
      if (copy == null) return await ask;
      try {
        return await ask.timeout(_patience);
      } catch (e) {
        if (!isOffline(e)) rethrow;
        shown = true;
        onAnswer?.call(false);
        return copy;
      }
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      // Deleted, or not theirs any more.
      if (status == 403 || status == 404) {
        await box.remove(path);
        if (path.startsWith('/plans/') && path.split('/').length == 3) {
          _listed(path.split('/').last, null);
        }
      }
      if (isOffline(e)) onAnswer?.call(false);
      rethrow;
    }
  }

  /// The trip as it is now, on the phone before this comes back. Never the
  /// older copy: without a connection it fails.
  Future<PlanView> saveCopy(String id) async {
    final json = _map(await _dio.get<dynamic>('/plans/$id'));
    await copies?.writeJson('/plans/$id', json);
    return PlanView.fromJson(json);
  }

  void keepCopy(String planId, Map<String, dynamic> json) =>
      _keep('/plans/$planId', json);

  /// Whether the server answers at all.
  Future<void> reach() async {
    final r = await _dio.get<dynamic>(_plansPath);
    _keep(_plansPath, r.data);
  }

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

  Future<List<SeasonCard>> seasons() async =>
      _list(await _dio.get<dynamic>('/planner/seasons'))
          .map(SeasonCard.fromJson)
          .toList();

  Future<MonthGuides> monthGuides() async =>
      MonthGuides.fromJson(_map(await _dio.get('/planner/month-guides')));

  static String _page(String id, GuideKind kind) =>
      '/planner/guide/${kind.path}/${Uri.encodeComponent(id)}';

  Future<GuidePage> guidePage(
    String id, {
    GuideKind kind = GuideKind.place,
  }) async =>
      GuidePage.fromJson(_map(await _dio.get(_page(id, kind))), kind: kind);

  Future<List<IndiaState>> indiaStates() async => [
    for (final m
        in (_map(await _dio.get('/planner/guide/states'))['states'] as List? ??
                const [])
            .whereType<Map>())
      IndiaState.fromJson(m.cast()),
  ];

  Future<List<IndiaPlace>> indiaPlaces() async => [
    for (final m
        in (_map(await _dio.get('/planner/guide/india/places'))['places']
                    as List? ??
                const [])
            .whereType<Map>())
      IndiaPlace.fromJson(m.cast()),
  ];

  /// Every country and place with a page of its own.
  Future<GuideList> guideList() async =>
      GuideList.fromJson(_map(await _dio.get('/planner/guide/places')));

  /// Pages and trips by what they are about, not by their name.
  Future<SmartFinds> smartSearch(String q) async => SmartFinds.fromJson(
    _map(await _dio.get('/planner/guide/search', queryParameters: {'q': q})),
  );

  /// The countries with a page: their name, and the id of the page.
  Future<Map<String, String>> guideCountries() async => {
    for (final m
        in (_map(await _dio.get('/planner/guide/places'))['countries']
                    as List? ??
                const [])
            .whereType<Map>())
      _s(m['name']): _s(m['id']),
  };

  /// A question about a place or a country, without a trip.
  Future<String> askGuide(
    String id,
    String message, {
    GuideKind kind = GuideKind.place,
    List<({bool me, String text})> history = const [],
  }) async => _s(
    _map(
      await _dio.post<dynamic>(
        '${_page(id, kind)}/ask',
        data: {
          'message': message,
          'history': [
            for (final h in history) {'me': h.me, 'text': h.text},
          ],
        },
        options: _slow,
      ),
    )['answer'],
  );

  /// Of trips to [country], or for Home without one.
  Future<List<TripReel>> reels([String country = '']) async => _list(
    await _dio.get<dynamic>(
      '/planner/videos',
      queryParameters: {if (country.isNotEmpty) 'country': country},
    ),
  ).map(TripReel.fromJson).toList();

  Future<ProView> pro() async =>
      ProView.fromJson(_map(await _dio.get<dynamic>('/me/pro')));

  /// They want to hear when Pro opens.
  Future<ProView> waitForPro() async =>
      ProView.fromJson(_map(await _dio.post<dynamic>('/me/pro/wait')));

  /// `play` or `open`, for the creator's numbers.
  Future<void> reelSeen(String id, String what) async =>
      _dio.post<dynamic>('/planner/videos/$id/seen', data: {'what': what});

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

  Future<TripReviewList> tripReviews(String id) async =>
      TripReviewList.fromJson(
        _map(await _dio.get<dynamic>('/planner/templates/$id/reviews')),
      );

  Future<TripReviewList> reviewTrip(String id, int rating, String text) async =>
      TripReviewList.fromJson(
        _map(
          await _dio.put<dynamic>(
            '/planner/templates/$id/review',
            data: {'rating': rating, 'text': text},
          ),
        ),
      );

  Future<TripReviewList> removeTripReview(String id) async =>
      TripReviewList.fromJson(
        _map(await _dio.delete<dynamic>('/planner/templates/$id/review')),
      );

  Future<TemplateDetail> template(String id) async => TemplateDetail.fromJson(
    _map(await _dio.get<dynamic>('/planner/templates/$id')),
  );

  Future<TemplateDetail> unlock(String id) async => TemplateDetail.fromJson(
    _map(await _dio.post<dynamic>('/planner/templates/$id/unlock')),
  );

  /// The agent can take most of a minute when it is busy.
  static final _slow = Options(receiveTimeout: const Duration(seconds: 90));

  /// How people can get to a destination, learned with its areas.
  final Map<String, List<String>> modesTo = {};

  Future<List<TripArea>> areas(String destination) async {
    final m = _map(
      await _dio.get<dynamic>(
        '/planner/areas',
        queryParameters: {'destination': destination},
      ),
    );
    modesTo[destination] = [
      for (final mode in m['modes'] as List? ?? const ['Flight']) '$mode',
    ];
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
                  if (d.overnight.isNotEmpty) 'overnight': d.overnight,
                  if (d.home) 'home': true,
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
    DateTime? now,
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
          // The clock where they are, never the place.
          if (now != null)
            'now': {
              'date': ymd(now),
              'time':
                  '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
            },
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

  // ── Bookings by email ──

  /// Nothing to show while the server does not know about it.
  Future<FoundInbox> foundInbox() async {
    try {
      return FoundInbox.fromJson(
        _map(await _dio.get<dynamic>('/me/found-bookings')),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const FoundInbox();
      rethrow;
    }
  }

  /// [planId]: with its days worked out for that trip.
  Future<FoundMail> foundMail(String id, {String planId = ''}) async =>
      FoundMail.fromJson(
        _map(
          await _dio.get<dynamic>(
            '/me/found-bookings/$id',
            queryParameters: {if (planId.isNotEmpty) 'planId': planId},
          ),
        ),
      );

  Future<({PlanView plan, String undo})> confirmFound(
    String id,
    String planId,
    List<Map<String, dynamic>> bookings, {
    String startDate = '',
  }) async => _done(
    await _dio.post<dynamic>(
      '/me/found-bookings/$id/confirm',
      data: {
        'planId': planId,
        'bookings': bookings,
        if (startDate.isNotEmpty) 'startDate': startDate,
      },
      options: _slow,
    ),
  );

  Future<void> dismissFound(String id) =>
      _dio.delete<dynamic>('/me/found-bookings/$id');

  Future<void> reopenFound(String id) =>
      _dio.post<dynamic>('/me/found-bookings/$id/reopen');

  Future<void> forgetSender(String address) => _dio.delete<dynamic>(
    '/me/found-bookings/senders/${Uri.encodeComponent(address)}',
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

  Future<({PlanView plan, List<EmailInvite> results})> inviteByEmail(
    String id,
    List<String> emails,
    String role,
  ) async {
    final m = _map(
      await _dio.post<dynamic>(
        '/plans/$id/invite/email',
        data: {'emails': emails, 'role': role},
        options: _slow,
      ),
    );
    return (
      plan: PlanView.fromJson((m['plan'] as Map).cast<String, dynamic>()),
      results: [
        for (final r in (m['results'] as List? ?? const []).whereType<Map>())
          EmailInvite(_s(r['email']), _s(r['state']), _s(r['message'])),
      ],
    );
  }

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
  Future<void> leave(String id, String userId) async {
    await _dio.delete<dynamic>('/plans/$id/people/$userId');
    _listed(id, null);
  }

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
    String q, {
    String kind = '',
  }) async => PlaceSearchResult.fromJson(
    _map(
      await _dio.get<dynamic>(
        '/planner/search',
        queryParameters: {
          'destination': destination,
          'place': place,
          'q': q,
          if (kind.isNotEmpty) 'kind': kind,
        },
      ),
    ),
  );

  Future<({bool fromAi, AiStop? stopped, List<DraftItem> ideas})> dayIdeas(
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
      stopped: AiStop.maybe(m['stopped']),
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

  Future<List<TripCard>> boughtTrips() async =>
      _list(await _dio.get<dynamic>('/me/bought-trips'))
          .map(TripCard.fromJson)
          .toList();

  /// Trips kept for later, newest first.
  Future<List<TripCard>> savedTrips() async =>
      _list(await _dio.get<dynamic>('/me/saved/trips'))
          .map(TripCard.fromJson)
          .toList();

  Future<void> saveTrip(String id) =>
      _dio.put<dynamic>('/planner/templates/$id/saved');
  Future<void> unsaveTrip(String id) =>
      _dio.delete<dynamic>('/planner/templates/$id/saved');

  Future<List<PlanSummary>> myPlans() async =>
      ((await _kept(_plansPath)) as List)
          .whereType<Map>()
          .map((e) => PlanSummary.fromJson(e.cast<String, dynamic>()))
          .toList();

  Future<PlanView> create({
    required Answers answers,
    required String mode,
    String? templateId,
    List<RouteStop>? route,
    List<Map<String, dynamic>>? items,
    Map<String, dynamic> journey = const {},
    bool forCreator = false,
  }) async {
    final plan = _map(
      await _dio.post<dynamic>(
        forCreator ? '/me/studio/trips/build' : '/plans',
        data: {
          'answers': {
            ...answers.toJson(),
            // No month picked means any month, not the next one.
            if (forCreator) 'month': answers.month,
          },
          'mode': mode,
          'templateId': ?templateId,
          if (route != null) 'route': [for (final s in route) s.toJson()],
          'items': ?items,
          if (journey.isNotEmpty) 'journey': journey,
        },
        options: _slow,
      ),
    );
    keepCopy(_s(plan['id']), plan);
    return PlanView.fromJson(plan);
  }

  /// The days of a trip as a new one of their own, from [start] or undated.
  Future<PlanView> copyPlan(String id, {DateTime? start}) async {
    final plan = _map(
      await _dio.post<dynamic>(
        '/plans/$id/copy',
        data: {if (start != null) 'startDate': ymd(start)},
      ),
    );
    keepCopy(_s(plan['id']), plan);
    return PlanView.fromJson(plan);
  }

  /// A trip they took as a draft on the creator's side.
  Future<PlanView> sellTrip(
    String id, {
    bool story = true,
    List<String> photos = const [],
  }) async => PlanView.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/me/studio/trips/from-plan',
        data: {'planId': id, 'story': story, 'photos': photos},
      ),
    ),
  );

  /// Words for the days without any. Nothing is saved by this.
  Future<JournalDraft> writeJournal(String id, {String memories = ''}) async =>
      JournalDraft.fromJson(
        _map(
          await _dio.post<dynamic>(
            '/plans/$id/journal/write',
            data: {'memories': memories},
            options: _slow,
          ),
        ),
      );

  Future<PlanView> plan(String id) async => PlanView.fromJson(
    ((await _kept('/plans/$id')) as Map).cast<String, dynamic>(),
  );

  /// The weather of each day. Empty while the trip has no dates.
  Future<TripWeather> weather(String id) async =>
      TripWeather.fromJson(_map(await _dio.get<dynamic>('/plans/$id/weather')));

  Future<void> deletePlan(String id) async {
    await _dio.delete<dynamic>('/plans/$id');
    _listed(id, null);
  }

  Future<PlanView> setStop(
    String id,
    String stopId,
    Map<String, dynamic> body,
  ) async => PlanView.fromJson(
    _map(await _dio.patch<dynamic>('/plans/$id/stops/$stopId', data: body)),
  );

  Future<PlanView> addItem(String id, Map<String, dynamic> body) async =>
      PlanView.fromJson(
        _map(await _dio.post<dynamic>('/plans/$id/items', data: body)),
      );

  Future<PlanView> setJourney(
    String id,
    String leg,
    String mode, {
    bool booked = false,
  }) async => PlanView.fromJson(
    _map(
      await _dio.put<dynamic>(
        '/plans/$id/journey/$leg',
        data: {'mode': mode, if (booked) 'booked': true},
      ),
    ),
  );

  Future<PlanView> nameDay(String id, int day, String title) async =>
      PlanView.fromJson(
        _map(
          await _dio.put<dynamic>(
            '/plans/$id/days/$day/title',
            data: {'title': title},
          ),
        ),
      );

  Future<PlanView> rename(String id, String title) async => PlanView.fromJson(
    _map(await _dio.put<dynamic>('/plans/$id/title', data: {'title': title})),
  );

  Future<PlanView> setHomeNight(String id, bool on) async => PlanView.fromJson(
    _map(await _dio.put<dynamic>('/plans/$id/home-night', data: {'on': on})),
  );

  Future<PlanView> patchItem(
    String id,
    String itemId,
    Map<String, dynamic> body,
  ) async => PlanView.fromJson(
    _map(await _dio.patch<dynamic>('/plans/$id/items/$itemId', data: body)),
  );

  Future<Journal> journal(String id) async => Journal.fromJson(
    ((await _kept('/plans/$id/journal')) as Map).cast<String, dynamic>(),
  );

  /// [photoId] is made on the phone: sent twice, it is still one photo.
  Future<Journal> addPhoto(
    String id,
    int day,
    String dataUrl,
    String photoId,
  ) async => Journal.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/plans/$id/photos',
        data: {'id': photoId, 'day': day, 'dataUrl': dataUrl},
        // A large picture on a slow connection.
        options: Options(
          sendTimeout: const Duration(minutes: 2),
          receiveTimeout: const Duration(minutes: 1),
        ),
      ),
    ),
  );

  Future<Journal> patchPhoto(
    String id,
    String photoId,
    Map<String, dynamic> body,
  ) async => Journal.fromJson(
    _map(await _dio.patch<dynamic>('/plans/$id/photos/$photoId', data: body)),
  );

  Future<Journal> removePhoto(String id, String photoId) async =>
      Journal.fromJson(
        _map(await _dio.delete<dynamic>('/plans/$id/photos/$photoId')),
      );

  Future<Journal> shareJournal(String id, Map<String, dynamic> body) async =>
      Journal.fromJson(
        _map(await _dio.put<dynamic>('/plans/$id/journal/share', data: body)),
      );

  Future<PlanView> startTrip(String id, bool on) async => PlanView.fromJson(
    _map(
      on
          ? await _dio.put<dynamic>('/plans/$id/start')
          : await _dio.delete<dynamic>('/plans/$id/start'),
    ),
  );

  Future<PlanView> setVisit(String id, String itemId, String state) async =>
      PlanView.fromJson(
        _map(
          await _dio.put<dynamic>(
            '/plans/$id/items/$itemId/visit',
            data: {'state': state},
          ),
        ),
      );

  Future<PlanView> closeDay(
    String id,
    int day,
    Map<String, dynamic> body,
  ) async => PlanView.fromJson(
    _map(await _dio.put<dynamic>('/plans/$id/days/$day/close', data: body)),
  );

  Future<PlanView> reopenDay(String id, int day) async => PlanView.fromJson(
    _map(await _dio.delete<dynamic>('/plans/$id/days/$day/close')),
  );

  Future<PlanView> removeItem(String id, String itemId) async =>
      PlanView.fromJson(
        _map(await _dio.delete<dynamic>('/plans/$id/items/$itemId')),
      );

  /// Similar stays or more to do around what is on screen.
  Future<NearbyPlaces> nearby(NearbyAsk ask) async => NearbyPlaces.fromJson(
    _map(await _dio.post<dynamic>('/planner/nearby', data: ask.toJson())),
    sold: !ask.food,
  );

  Future<Deals> deals(NearbyAsk ask) async => Deals.fromJson(
    _map(await _dio.post<dynamic>('/planner/deals', data: ask.toJson())),
  );

  Future<GooglePlace?> placeDetails(PlaceAsk ask) async => GooglePlace.maybe(
    _map(
      await _dio.post<dynamic>('/planner/place', data: ask.toJson()),
    )['google'],
  );

  Future<PlacePhoto?> placePhoto(PlaceAsk ask) async {
    final m = _map(
      await _dio.post<dynamic>('/planner/photo', data: ask.toJson()),
    )['photo'];
    return m is Map && '${m['name'] ?? ''}'.isNotEmpty
        ? PlacePhoto(
            name: '${m['name']}',
            by: '${m['by'] ?? ''}',
            byUrl: '${m['byUrl'] ?? ''}',
          )
        : null;
  }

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
            '/plans/$id/checks/${Uri.encodeComponent(checkId)}',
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

  /// [want]: `eat` for food only, `do` for things to do with who sells them.
  Future<PlaceSearchResult> searchPlaces(
    String id,
    int day,
    String q, {
    String want = '',
  }) async =>
      PlaceSearchResult.fromJson(
        _map(
          await _dio.get<dynamic>(
            '/plans/$id/places',
            queryParameters: {
              'day': day,
              'q': q,
              if (want.isNotEmpty) 'want': want,
            },
          ),
        ),
      );

  Future<PlanView> addFile(
    String id,
    String at,
    String fileName,
    String dataUrl,
  ) async => PlanView.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/plans/$id/$at/files',
        data: {'fileName': fileName, 'dataUrl': dataUrl},
        options: Options(
          sendTimeout: const Duration(minutes: 2),
          receiveTimeout: const Duration(minutes: 2),
        ),
      ),
    ),
  );

  Future<PlanView> removeFile(String id, String at, String fileId) async =>
      PlanView.fromJson(
        _map(await _dio.delete<dynamic>('/plans/$id/$at/files/$fileId')),
      );

  Future<PlanView> addLink(
    String id,
    String at,
    String url,
    String label,
  ) async => PlanView.fromJson(
    _map(
      await _dio.post<dynamic>(
        '/plans/$id/$at/links',
        data: {'url': url, 'label': label},
      ),
    ),
  );

  Future<PlanView> removeLink(String id, String at, String linkId) async =>
      PlanView.fromJson(
        _map(await _dio.delete<dynamic>('/plans/$id/$at/links/$linkId')),
      );

  Future<PlanView> chooseCheck(
    String id,
    String checkId,
    String choice,
  ) async => PlanView.fromJson(
    _map(
      await _dio.patch<dynamic>(
        '/plans/$id/checks/${Uri.encodeComponent(checkId)}',
        data: {'choice': choice},
      ),
    ),
  );

  Future<PlanView> setTravelers(String id, List<String> ids) async =>
      PlanView.fromJson(
        _map(
          await _dio.put<dynamic>('/plans/$id/travelers', data: {'ids': ids}),
        ),
      );

  static String _packingPath(String planId) => '/plans/$planId/packing';

  Future<PackingList> packing(String planId) async => PackingList.fromJson(
    ((await _kept(_packingPath(planId))) as Map).cast<String, dynamic>(),
  );

  /// The whole list comes back after every change: the copy follows it.
  PackingList _packed(String planId, Response<dynamic> r) {
    _keep(_packingPath(planId), r.data);
    return PackingList.fromJson(_map(r));
  }

  Future<PackingList> addPacking(
    String planId,
    List<PackingIdea> things, {
    bool packed = false,
  }) async => _packed(
    planId,
    await _dio.post<dynamic>(
      '/plans/$planId/packing',
      data: {
        'items': [
          for (final t in things)
            {'title': t.title, 'group': t.group, 'packed': packed},
        ],
      },
    ),
  );

  Future<PackingList> copyPacking(String planId, String from) async => _packed(
    planId,
    await _dio.post<dynamic>(
      '/plans/$planId/packing/copy',
      data: {'from': from},
    ),
  );

  Future<PackingList> unpack(String planId) async => _packed(
    planId,
    await _dio.post<dynamic>('/plans/$planId/packing/unpack'),
  );

  Future<PackingList> editPacking(
    String planId,
    String id,
    Map<String, dynamic> body,
  ) async => _packed(
    planId,
    await _dio.patch<dynamic>('/plans/$planId/packing/$id', data: body),
  );

  Future<PackingList> removePacking(String planId, String id) async =>
      _packed(planId, await _dio.delete<dynamic>('/plans/$planId/packing/$id'));

  Future<List<TravelerProfile>> travelers() async => [
    for (final m
        in (_map(await _dio.get<dynamic>('/me/travelers'))['travelers']
                as List? ??
            const []))
      TravelerProfile.fromJson(m as Map<String, dynamic>),
  ];

  /// Adds someone new when the id is empty. Gives back their id.
  Future<String> saveTraveler(TravelerProfile t) async {
    final body = {
      'name': t.name,
      'passportCountry': t.passportCountry,
      'passportExpiry': t.passportExpiry.isEmpty ? null : t.passportExpiry,
      'isMe': t.isMe,
      'visas': [for (final v in t.visas) v.toJson()],
    };
    if (t.id.isEmpty) {
      return _s(
        _map(await _dio.post<dynamic>('/me/travelers', data: body))['id'],
      );
    }
    await _dio.put<dynamic>('/me/travelers/${t.id}', data: body);
    return t.id;
  }

  Future<void> removeTraveler(String id) =>
      _dio.delete<dynamic>('/me/travelers/$id');

  /// A ticket itself, to keep on the phone.
  Future<Uint8List> fileBytes(String id, String fileId) async {
    final r = await _dio.get<List<int>>(
      mediaUrl(await fileLink(id, fileId)),
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(minutes: 1),
      ),
    );
    return Uint8List.fromList(r.data ?? const []);
  }

  /// Creators who planned a trip to [country] and offer something.
  Future<List<Expert>> experts(String country) async => _list(
    await _dio.get<dynamic>(
      '/planner/experts',
      queryParameters: {'country': country},
    ),
  ).map(Expert.fromJson).toList();

  /// A short-lived link that opens without a token; relative to the API base.
  Future<String> fileLink(String id, String fileId) async =>
      _s(_map(await _dio.get<dynamic>('/plans/$id/files/$fileId/link'))['url']);
}

String _s(Object? v) => v is String ? v : '';
