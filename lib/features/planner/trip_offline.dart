import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/private_box.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'trip_photos.dart';
import 'trip_reminders.dart';
import 'trip_save.dart';

/// A trip without a connection. Trips are read from a copy on the phone, and
/// ticks, closed days and photos wait in line until they can be sent.

/// Whether nothing came back at all, as opposed to an answer we do not like.
bool isOffline(Object e) =>
    e is TimeoutException ||
    (e is DioException &&
        e.response == null &&
        e.type != DioExceptionType.cancel &&
        e.type != DioExceptionType.badCertificate);

/// The server is there but cannot do it now: worth another try.
bool isBusy(Object e) {
  if (e is! DioException) return false;
  final status = e.response?.statusCode ?? 0;
  return status == 401 || status == 429 || status >= 500;
}

/// How long to wait before a tick goes in line instead.
const changePatience = Duration(seconds: 8);

/// Something done on the trip that the server does not know yet.
class TripChangeLater {
  const TripChangeLater._(this.plan, this.kind, this.target, this.body);

  TripChangeLater.start(String plan, bool on, DateTime now)
    : this._(plan, 'start', '', {
        'on': on,
        'at': now.toUtc().toIso8601String(),
      });
  TripChangeLater.visit(String plan, String itemId, String state)
    : this._(plan, 'visit', itemId, {'state': state});
  TripChangeLater.close(
    String plan,
    int day,
    Map<String, dynamic> body,
    DateTime now,
  ) : this._(plan, 'close', '$day', {
        'day': body,
        'at': now.toUtc().toIso8601String(),
      });
  TripChangeLater.reopen(String plan, int day)
    : this._(plan, 'reopen', '$day', const {});

  final String plan;
  final String kind;

  /// The item, or the number of the day.
  final String target;
  final Map<String, dynamic> body;

  Map<String, dynamic> toJson() => {
    'plan': plan,
    'kind': kind,
    'target': target,
    'body': body,
  };
  static TripChangeLater? maybe(Object? raw) => raw is! Map
      ? null
      : TripChangeLater._(
          '${raw['plan']}',
          '${raw['kind']}',
          '${raw['target']}',
          Map<String, dynamic>.from(raw['body'] as Map? ?? const {}),
        );

  Map<String, dynamic> get _day =>
      Map<String, dynamic>.from(body['day'] as Map? ?? const {});

  Future<PlanView> send(PlannerRepository repo) => switch (kind) {
    'start' => repo.startTrip(plan, body['on'] == true),
    'visit' => repo.setVisit(plan, target, '${body['state']}'),
    'close' => repo.closeDay(plan, int.parse(target), _day),
    _ => repo.reopenDay(plan, int.parse(target)),
  };

  /// The day has changed for somebody else since: what they wrote is still
  /// kept, and the ticks that still fit.
  Future<PlanView?> sendWhatFits(PlannerRepository repo) async {
    if (kind != 'close') return null;
    final day = _day;
    Future<void> tick(String list) async {
      for (final id in day[list] as List? ?? const []) {
        try {
          await repo.setVisit(plan, '$id', list);
        } catch (e) {
          if (isOffline(e) || isBusy(e)) rethrow;
        }
      }
    }

    await tick('visited');
    await tick('skipped');
    return repo.closeDay(plan, int.parse(target), {'line': day['line'] ?? ''});
  }

  /// Shows it on the trip as the server will once it knows. [json] is changed.
  void applyTo(Map<String, dynamic> json) {
    final progress = json['progress'] = <String, dynamic>{
      ...?(json['progress'] as Map?)?.cast<String, dynamic>(),
    };
    if (kind == 'start') {
      final on = body['on'] == true;
      if (!on) {
        progress['startedAt'] = progress['endedAt'] = '';
      } else if ('${progress['startedAt'] ?? ''}'.isEmpty) {
        progress['startedAt'] = body['at'];
      }
      return;
    }
    final days = [
      for (final d in json['days'] as List? ?? const [])
        if (d is Map<String, dynamic>) d,
    ];
    if (kind == 'visit') {
      for (final d in days) {
        for (final i in d['items'] as List? ?? const []) {
          if (i is Map && i['id'] == target) i['visit'] = body['state'];
        }
      }
      return;
    }
    final day = days.where((d) => '${d['n']}' == target).firstOrNull;
    if (day == null) return;
    if (kind == 'reopen') {
      day['closedAt'] = day['line'] = '';
      if (day['last'] == true) progress['endedAt'] = '';
      return;
    }
    final closed = _day;
    day['closedAt'] = body['at'];
    day['line'] = closed['line'] ?? '';
    // One that was over before anybody started it has nothing to finish.
    if (day['last'] == true && '${progress['startedAt'] ?? ''}'.isNotEmpty) {
      progress['endedAt'] = body['at'];
    }
    final items = day['items'] = [...day['items'] as List? ?? const []];
    for (final i in items) {
      if (i is! Map) continue;
      if ((closed['visited'] as List? ?? const []).contains(i['id'])) {
        i['visit'] = 'visited';
      }
      if ((closed['skipped'] as List? ?? const []).contains(i['id'])) {
        i['visit'] = 'skipped';
      }
    }
    for (final m in closed['moved'] as List? ?? const []) {
      final item = items
          .whereType<Map<String, dynamic>>()
          .where((i) => i['id'] == (m as Map)['id'])
          .firstOrNull;
      final to = days.where((d) => d['n'] == (m as Map)['day']).firstOrNull;
      if (item == null || to == null) continue;
      items.remove(item);
      item
        ..['day'] = to['n']
        ..['visit'] = '';
      to['items'] = [...to['items'] as List? ?? const [], item]
        ..sort((a, b) => _time(a).compareTo(_time(b)));
    }
  }

  // Without a time: at the end.
  static String _time(Object? i) {
    final t = '${(i as Map)['time'] ?? ''}';
    return t.isEmpty ? '99' : t;
  }
}

/// A copy that can be changed without changing the first.
Object? _copy(Object? v) => switch (v) {
  Map() => <String, dynamic>{
    for (final e in v.entries) '${e.key}': _copy(e.value),
  },
  List() => [for (final e in v) _copy(e)],
  _ => v,
};

/// [json] of a trip with what is still waiting for it.
Map<String, dynamic> withWaiting(
  Map<String, dynamic> json,
  String id,
  List<TripChangeLater> waiting,
) {
  final mine = waiting.where((c) => c.plan == id).toList();
  if (mine.isEmpty) return json;
  final copy = _copy(json) as Map<String, dynamic>;
  for (final c in mine) {
    c.applyTo(copy);
  }
  return copy;
}

/// What the server would not take, until they have seen it.
final refusedProvider = NotifierProvider<RefusedCount, int>(RefusedCount.new);

class RefusedCount extends Notifier<int> {
  @override
  int build() => 0;
  void seen() => state = 0;
  void one() => state++;
}

/// Ticks and closed days in line, in the order they were made.
final tripOutboxProvider = NotifierProvider<TripOutbox, List<TripChangeLater>>(
  TripOutbox.new,
);

class TripOutbox extends Notifier<List<TripChangeLater>> {
  static const _file = 'outbox';

  late Future<void> ready;
  bool _running = false;

  PrivateBox get _box => ref.read(privateBoxProvider);

  @override
  List<TripChangeLater> build() {
    ready = _load();
    return const [];
  }

  Future<void> _load() async {
    final raw = await _box.readJson(_file);
    if (!ref.mounted || raw is! List || raw.isEmpty) return;
    state = [for (final r in raw) ?TripChangeLater.maybe(r), ...state];
  }

  Future<void> _save() =>
      _box.writeJson(_file, [for (final c in state) c.toJson()]);

  List<TripChangeLater> get waiting => ref.mounted ? state : const [];

  bool has(String plan) => state.any((c) => c.plan == plan);

  Future<void> add(TripChangeLater c) async {
    await ready;
    final last = state.lastOrNull;
    // Ticked and unticked again: only the last one counts.
    final again =
        !_running &&
        c.kind == 'visit' &&
        last?.kind == 'visit' &&
        last?.plan == c.plan &&
        last?.target == c.target;
    state = [
      for (final o in state)
        if (!again || o != last) o,
      c,
    ];
    await _save();
  }

  /// Nothing of a trip that is gone has to be sent.
  Future<void> forget(String plan) async {
    state = [
      for (final c in state)
        if (c.plan != plan) c,
    ];
    await _save();
  }

  void empty() => state = const [];

  /// Sends what is waiting, one by one. False: there is no connection.
  Future<bool> flush() async {
    await ready;
    if (_running || !ref.mounted) return true;
    _running = true;
    try {
      while (ref.mounted && state.isNotEmpty) {
        final next = state.first;
        final repo = ref.read(plannerRepositoryProvider);
        PlanView? plan;
        try {
          try {
            plan = await next.send(repo).timeout(const Duration(seconds: 30));
          } catch (e) {
            if (isOffline(e) || isBusy(e)) rethrow;
            try {
              plan = await next.sendWhatFits(repo);
            } catch (e) {
              if (isOffline(e) || isBusy(e)) rethrow;
            }
            if (plan == null) ref.read(refusedProvider.notifier).one();
          }
        } catch (e) {
          return !isOffline(e);
        }
        if (!ref.mounted) return true;
        state = [
          for (final c in state)
            if (c != next) c,
        ];
        await _save();
        if (!ref.mounted) return true;
        if (ref.exists(planProvider(next.plan))) {
          final open = ref.read(planProvider(next.plan).notifier);
          plan == null ? unawaited(open.refreshQuietly()) : open.show(plan);
        }
        if (state.isEmpty) ref.invalidate(myPlansProvider);
      }
      return true;
    } finally {
      _running = false;
    }
  }
}

/// Whether the last thing we asked for did not come back. While it is so, the
/// app looks again every now and then and sends what is waiting.
final offlineProvider = NotifierProvider<OfflineController, bool>(
  OfflineController.new,
);

class OfflineController extends Notifier<bool> {
  static const _again = Duration(seconds: 20);
  Timer? _timer;
  bool _busy = false;

  @override
  bool build() {
    ref.onDispose(() => _timer?.cancel());
    return false;
  }

  void lost() {
    if (!ref.mounted) return;
    state = true;
    _later();
  }

  /// An answer came in.
  void back() {
    if (!ref.mounted || !state) return;
    state = false;
    unawaited(send());
  }

  /// The server is too busy for it now.
  void again() {
    if (ref.mounted) _later();
  }

  void _later() {
    _timer?.cancel();
    _timer = Timer(state ? _again : _again * 3, send);
  }

  /// Sends what is waiting, and finds out whether there is a connection.
  Future<void> send() async {
    if (_busy) return;
    _busy = true;
    _timer?.cancel();
    try {
      if (ref.read(sessionProvider).value == null) return;
      if (state) {
        try {
          await ref
              .read(plannerRepositoryProvider)
              .reach()
              .timeout(const Duration(seconds: 10));
        } catch (e) {
          if (isOffline(e)) return;
        }
        if (!ref.mounted) return;
      }
      final ok = await ref.read(tripOutboxProvider.notifier).flush();
      if (!ref.mounted) return;
      state = !ok;
      if (ok) await ref.read(photoQueueProvider.notifier).run();
    } finally {
      _busy = false;
      if (ref.mounted &&
          (state ||
              ref.read(tripOutboxProvider).isNotEmpty ||
              ref.read(photoQueueProvider).waiting.isNotEmpty)) {
        _later();
      }
    }
  }
}

/// How much is only on this phone. It is lost on sign-out.
int waitingOf(WidgetRef ref) =>
    ref.read(tripOutboxProvider).length +
    ref.read(photoQueueProvider).waiting.length;

/// Around the app: sends what was left from last time, also when it comes back
/// to the front, and empties the phone's copy on sign-out.
class TripSync extends ConsumerStatefulWidget {
  const TripSync({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<TripSync> createState() => _TripSyncState();
}

class _TripSyncState extends ConsumerState<TripSync>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(sessionProvider, (before, now) {
      if (now.isLoading) return;
      if (now.value != null && before?.value == null) _send();
      if (now.value == null && before?.value != null) _empty();
    }, fireImmediately: true);
  }

  Future<void> _send() async {
    await ref.read(tripOutboxProvider.notifier).ready;
    if (!mounted) return;
    await ref.read(photoQueueProvider.notifier).ready;
    if (mounted) await ref.read(offlineProvider.notifier).send();
    if (mounted && !ref.read(offlineProvider)) {
      await ref.read(savedTripsProvider.notifier).refresh();
    }
  }

  Future<void> _empty() async {
    ref.read(tripOutboxProvider.notifier).empty();
    ref.read(photoQueueProvider.notifier).empty();
    ref.read(savedTripsProvider.notifier).empty();
    final box = ref.read(privateBoxProvider);
    await ref.read(remindersProvider.notifier).empty();
    await box.clear();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _send();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One quiet line: there is no connection, and what will be sent later.
class OfflineNote extends ConsumerWidget {
  const OfflineNote({super.key, this.planId});

  /// Only what waits for this trip. Null: everything.
  final String? planId;

  static bool shows(WidgetRef ref) =>
      ref.watch(offlineProvider) ||
      ref.watch(tripOutboxProvider).isNotEmpty ||
      ref.watch(refusedProvider) > 0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    bool mine(String id) => planId == null || id == planId;
    final waiting =
        ref.watch(tripOutboxProvider).where((c) => mine(c.plan)).length +
        ref
            .watch(photoQueueProvider)
            .waiting
            .where((p) => mine(p.planId))
            .length;
    final offline = ref.watch(offlineProvider);
    final refused = ref.watch(refusedProvider);
    return Semantics(
      liveRegion: true,
      child: HueCard(
        color: Hue.sand,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              offline ? Icons.cloud_off_rounded : Icons.cloud_upload_outlined,
              size: 20,
              color: Hue.ink2,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                [
                  if (offline) 'No connection. This is the copy on your phone.',
                  if (waiting > 0)
                    offline
                        ? 'What you add is sent when you are back online.'
                        : 'Sending what you added',
                  if (refused > 0)
                    '$refused ${refused == 1 ? 'change was' : 'changes were'} not saved: the trip has changed since. Look at your days again.',
                ].join(' '),
                style: Hue.body(14, color: Hue.ink2, height: 1.4),
              ),
            ),
            if (refused > 0)
              IconButton(
                tooltip: 'Close',
                onPressed: ref.read(refusedProvider.notifier).seen,
                icon: Icon(Icons.close_rounded, color: Hue.ink2),
              ),
          ],
        ),
      ),
    );
  }
}
