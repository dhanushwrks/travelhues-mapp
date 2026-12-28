import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../notifications/notifications.dart';
import '../planner/attachments.dart' show openExternal;
import '../planner/add_to_day.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';
import '../planner/saved_for_trip.dart';
import '../planner/travel_booking.dart' show planDayOptions;
import 'places_waiting.dart';
import 'reels_repository.dart';
import 'wishlist.dart';

/// One kept reel: what it shows, the places in it, and putting them on a trip.
/// Opened with a [link] it keeps that reel first.
class ReelScreen extends ConsumerStatefulWidget {
  const ReelScreen({super.key, this.id = '', this.link = ''});
  final String id;
  final String link;

  @override
  ConsumerState<ReelScreen> createState() => _ReelScreenState();
}

class _ReelScreenState extends ConsumerState<ReelScreen> {
  static const _every = Duration(seconds: 3);

  Reel? _reel;
  Object? _error;
  bool _busy = false;
  Timer? _next;

  /// The Google place chosen for each place of the reel. Not in here: left out.
  final _picks = <String, String>{};

  ReelsRepository get _repo => ref.read(reelsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _next?.cancel();
    try {
      final id = _reel?.id ?? widget.id;
      _show(id.isEmpty ? await _keepLink(widget.link) : await _repo.one(id));
    } catch (e) {
      if (!mounted) return;
      // While it is being read a missed answer is just asked for again.
      if (_reel?.reading ?? false) {
        _next = Timer(_every, _load);
      } else {
        setState(() => _error = e);
      }
    }
  }

  Future<Reel> _keepLink(String link) async {
    final kept = await _repo.add(link);
    if (mounted) ref.invalidate(myReelsProvider);
    // One read before has its places already; the short answer leaves them out.
    return kept.reading ? kept : _repo.one(kept.id);
  }

  void _show(Reel reel) {
    if (!mounted) return;
    final first = _reel == null || _reel!.reading;
    setState(() {
      _reel = reel;
      _error = null;
      if (first) {
        _picks.clear();
        for (final d in reel.days) {
          for (final p in d.places) {
            final id = p.savedPlaceId.isNotEmpty
                ? p.savedPlaceId
                : p.match?.placeId ?? '';
            if (id.isNotEmpty) _picks[p.key] = id;
          }
        }
      }
    });
    if (reel.reading) {
      _next = Timer(_every, _load);
    } else if (first) {
      ref.invalidate(myReelsProvider);
      // It may have become ready while they watched.
      ref.read(inboxProvider.notifier).seen('reel:${reel.id}', live: true);
    }
  }

  Future<void> _run(Future<void> Function() call) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await call();
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _again(Reel reel) =>
      _run(() async => _show(await _keepLink(reel.url)));

  Future<void> _keep(Reel reel) => _run(() async {
    await _repo.keep(reel.id, _picks);
    final fresh = await _repo.one(reel.id);
    if (!mounted) return;
    ref.invalidate(myReelsProvider);
    ref.invalidate(keptPlacesProvider);
    _show(fresh);
    hueToast(context, 'Saved. Find them under Saved');
  });

  Future<void> _remove(Reel reel) async {
    final ok = await showHueSheet<bool>(
      context,
      title: 'Remove this reel?',
      sub: reel.kept > 0
          ? 'The ${reel.kept == 1 ? 'place' : '${reel.kept} places'} you saved from it go too. Your trips stay as they are.'
          : 'It leaves your saved reels.',
      builder: (c, _) =>
          HueButton('Remove', onPressed: () => Navigator.of(c).pop(true)),
    );
    if (ok != true || !mounted) return;
    await _run(() async {
      await _repo.remove(reel.id);
      if (!mounted) return;
      ref.invalidate(myReelsProvider);
      ref.invalidate(keptPlacesProvider);
      _leave();
    });
  }

  void _leave() =>
      context.canPop() ? context.pop() : context.go('/account/saved');

  List<({ReelPlace place, ReelMatch match})> _chosen(Reel reel) => [
    for (final d in reel.days)
      for (final p in d.places)
        if ([
              ?p.match,
              ...p.options,
            ].where((m) => m.placeId == _picks[p.key]).firstOrNull
            case final m?)
          (place: p, match: m),
  ];

  @override
  Widget build(BuildContext context) {
    final reel = _reel;
    final chosen = reel == null
        ? const <({ReelPlace place, ReelMatch match})>[]
        : _chosen(reel);
    final unsaved = chosen
        .where((c) => c.place.savedPlaceId != c.match.placeId)
        .length;
    return HuePage(
      back: true,
      onBack: _leave,
      title: reel == null
          ? 'Your reel'
          : reel.destination.isEmpty
          ? 'Saved reel'
          : reel.destination,
      actions: [
        if (reel != null)
          HueRoundButton(
            icon: Icons.delete_outline_rounded,
            label: 'Remove this reel',
            onTap: () => _remove(reel),
          ),
      ],
      footer: reel == null || chosen.isEmpty
          ? null
          : Row(
              children: [
                if (unsaved > 0) ...[
                  Expanded(
                    child: HueButton(
                      'Save $unsaved ${unsaved == 1 ? 'place' : 'places'}',
                      busy: _busy,
                      onPressed: () => _keep(reel),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: HueButton(
                    'Add to a trip',
                    secondary: unsaved > 0,
                    onPressed: () => showAddToTrip(context, [
                      for (final c in chosen)
                        (category: c.place.category, place: c.match),
                    ], country: reel.country),
                  ),
                ),
              ],
            ),
      children: [
        if (_error != null)
          HueError(
            error: _error!,
            onRetry: () {
              setState(() => _error = null);
              _load();
            },
          )
        else if (reel == null)
          const HueLoading(height: 120)
        else ...[
          _ReelHead(reel: reel),
          if (reel.reading)
            HueCard(
              key: const ValueKey('reading'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Saved. Now finding the places', style: Hue.display(19)),
                  const SizedBox(height: 6),
                  Text(
                    'It takes about a minute. You can leave: it will be under Saved.',
                    style: Hue.body(13, color: Hue.muted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  HueProgress(reel.percent / 100),
                  const SizedBox(height: 10),
                  HueSwap(
                    id: reel.stage,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        reel.stage,
                        style: Hue.body(12, weight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (reel.status == 'failed')
            HueCard(
              key: const ValueKey('failed'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('The reel is saved', style: Hue.display(19)),
                  const SizedBox(height: 6),
                  Text(
                    'We could not find its places. ${reel.error}.',
                    style: Hue.body(13, color: Hue.muted, height: 1.4),
                  ),
                  if (reel.canRetry) ...[
                    const SizedBox(height: 16),
                    HueButton(
                      'Try again',
                      secondary: true,
                      busy: _busy,
                      onPressed: () => _again(reel),
                    ),
                  ],
                ],
              ),
            )
          else ...[
            if (reel.summary.isNotEmpty)
              Text(
                reel.summary,
                key: const ValueKey('summary'),
                style: Hue.body(14, color: Hue.ink2, height: 1.45),
              ),
            if (reel.found == 0)
              Text(
                'It does not name any places. The reel itself is saved.',
                style: Hue.body(14, color: Hue.muted),
              ),
            for (final d in reel.days)
              if (d.places.isNotEmpty)
                _DayPlaces(
                  key: ValueKey('day ${d.day}'),
                  title: reel.days.length > 1
                      ? 'Day ${d.day}${d.title.isEmpty ? '' : ' · ${d.title}'}'
                      : 'Places in it',
                  places: d.places,
                  picks: _picks,
                  onPick: (key, id) => setState(
                    () => id.isEmpty ? _picks.remove(key) : _picks[key] = id,
                  ),
                ),
            if (reel.found > 0)
              Text(
                'Read from the reel by AI, so check before you go. Places from Google Maps.',
                key: const ValueKey('credit'),
                style: Hue.body(12, color: Hue.muted, height: 1.4),
              ),
          ],
        ],
      ],
    );
  }
}

class _ReelHead extends StatelessWidget {
  const _ReelHead({required this.reel});
  final Reel reel;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(12),
    onTap: () => openExternal(context, reel.url),
    child: Row(
      children: [
        ReelThumb(reel: reel, width: 62, height: 84),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reel.author.isEmpty
                    ? reel.where
                    : '@${reel.author.replaceFirst('@', '')} on ${reel.where}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(14, weight: FontWeight.w700),
              ),
              if (reel.caption.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  reel.caption.replaceAll(RegExp(r'\s+'), ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(12, color: Hue.muted, height: 1.4),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Watch it on ${reel.where}',
                style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The reel's own picture, or a mark while there is none.
class ReelThumb extends StatelessWidget {
  const ReelThumb({
    super.key,
    required this.reel,
    this.width = 54,
    this.height = 70,
  });
  final Reel reel;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final blank = ColoredBox(
      color: Hue.sand,
      child: Center(
        child: Icon(Icons.play_arrow_rounded, color: Hue.ink2, size: 28),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: width,
        height: height,
        child: reel.thumbnail.isEmpty
            ? blank
            : StockArt(reel.thumbnail, fallback: blank),
      ),
    );
  }
}

class _DayPlaces extends StatelessWidget {
  const _DayPlaces({
    super.key,
    required this.title,
    required this.places,
    required this.picks,
    required this.onPick,
  });
  final String title;
  final List<ReelPlace> places;
  final Map<String, String> picks;

  /// An empty id leaves the place out.
  final void Function(String key, String placeId) onPick;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: Hue.body(16, weight: FontWeight.w800)),
      const SizedBox(height: 10),
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            for (final (i, p) in places.indexed) ...[
              if (i > 0) Divider(height: 1, color: Hue.hair),
              _row(context, p),
            ],
          ],
        ),
      ),
    ],
  );

  Widget _row(BuildContext context, ReelPlace p) {
    final all = [
      ?p.match,
      for (final o in p.options)
        if (o.placeId != p.match?.placeId) o,
    ];
    final picked = all.where((m) => m.placeId == picks[p.key]).firstOrNull;
    final saved = picked != null && picked.placeId == p.savedPlaceId;
    return MergeSemantics(
      child: Semantics(
        checked: picked != null,
        child: InkWell(
          onTap: all.isEmpty || saved
              ? null
              : () => picked != null
                    ? onPick(p.key, '')
                    : all.length == 1 || p.match != null
                    ? onPick(p.key, all.first.placeId)
                    : _choose(context, p, all),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(
              children: [
                KindMark(reelItemKind(p.category), size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        picked?.name ?? p.name,
                        style: Hue.body(14, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        all.isEmpty
                            ? 'Not on Google Maps'
                            : picked == null && p.match == null
                            ? 'Tap to pick the right one'
                            : [
                                if (picked?.rating case final r?)
                                  '${r.toStringAsFixed(1)} on Google',
                                if (p.tip.isNotEmpty)
                                  p.tip
                                else
                                  picked?.address ?? '',
                              ].where((e) => e.isNotEmpty).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(12, color: Hue.muted, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (saved)
                  Text(
                    'Saved',
                    style: Hue.body(
                      12,
                      weight: FontWeight.w700,
                      color: Hue.green,
                    ),
                  )
                else if (all.isNotEmpty)
                  HueTick(
                    done: picked != null,
                    color: Hue.green,
                    offColor: Hue.muted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _choose(
    BuildContext context,
    ReelPlace p,
    List<ReelMatch> all,
  ) async {
    final id = await showHueSheet<String>(
      context,
      title: 'Which one is it?',
      sub: 'The reel says "${p.name}".',
      builder: (c, _) => Column(
        children: [
          for (final m in all)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(m.name, style: Hue.body(15, weight: FontWeight.w700)),
              subtitle: Text(m.address, style: Hue.body(13, color: Hue.muted)),
              onTap: () => Navigator.of(c).pop(m.placeId),
            ),
        ],
      ),
    );
    if (id != null) onPick(p.key, id);
  }
}

typedef TripPlace = ({String category, ReelMatch place});

/// The body for adding a saved place, or one from a reel, to a day.
Map<String, dynamic> reelItemBody(
  int day,
  TripPlace t, {
  bool fromReel = true,
}) => {
  'day': day,
  'kind': reelItemKind(t.category),
  'title': t.place.name,
  'sub': t.place.address.length > 240
      ? t.place.address.substring(0, 240)
      : t.place.address,
  'source': fromReel ? 'reel' : 'search',
  if (t.place.lat != null && t.place.lng != null && t.place.placeId.isNotEmpty)
    'place': {
      'placeId': t.place.placeId,
      'lat': t.place.lat,
      'lng': t.place.lng,
      'address': t.place.address,
      'mapsUrl': t.place.mapsUrl,
      'photoName': '',
    },
};

/// Puts places on a day of one of the person's trips. [kept] opens on the trip
/// and the day that go to its town, and asks for the nights of a stay. With a
/// [country] it offers the trips that go there, or a new one. [trip]: opens on
/// this one.
Future<void> showAddToTrip(
  BuildContext context,
  List<TripPlace> places, {
  KeptPlace? kept,
  String country = '',
  String trip = '',
}) => showHueSheet<void>(
  context,
  title: places.length == 1
      ? 'Add ${places.first.place.name}'
      : 'Add ${places.length} places',
  sub: kept?.category == 'stay'
      ? 'Pick the trip, then the nights.'
      : 'Pick the trip and the day. You can move it later.',
  builder: (_, _) => _AddToTrip(
    places: places,
    kept: kept,
    country: country.isEmpty ? kept?.country ?? '' : country,
    trip: trip,
  ),
);

class _AddToTrip extends ConsumerStatefulWidget {
  const _AddToTrip({
    required this.places,
    this.kept,
    this.country = '',
    this.trip = '',
  });
  final List<TripPlace> places;
  final KeptPlace? kept;
  final String country;
  final String trip;

  @override
  ConsumerState<_AddToTrip> createState() => _AddToTripState();
}

class _AddToTripState extends ConsumerState<_AddToTrip> {
  late String _trip = widget.trip;

  /// Trips to other countries are shown too.
  bool _others = false;

  /// 0: not picked, so the first day in the town of the place.
  int _picked = 0;
  int _day = 1;
  bool _busy = false;

  Future<void> _add() async {
    setState(() => _busy = true);
    try {
      final left = await ref.read(planProvider(_trip).notifier).addItems([
        for (final p in widget.places)
          reelItemBody(
            _day,
            p,
            fromReel: widget.kept?.reelId.isNotEmpty ?? true,
          ),
      ]);
      if (!mounted) return;
      final router = GoRouter.of(context);
      hueToast(
        context,
        left.isEmpty
            ? 'Added to day $_day'
            : left.length == widget.places.length
            ? 'Already on day $_day'
            : 'Added. Already there: ${left.join(', ')}',
        action: 'Open trip',
        onAction: () => router.push('/trips/plan/$_trip?day=$_day'),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      hueToast(context, hueError(e));
    }
  }

  /// The places wait, and are offered again once that trip is there.
  void _newTrip() {
    final country = widget.country;
    ref
        .read(placesWaitingProvider)
        .keep(country: country, places: widget.places, kept: widget.kept);
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(
      country.isEmpty
          ? '/trips/new'
          : '/trips/new?to=${Uri.encodeQueryComponent(country)}',
    );
  }

  Widget _link(String text, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: TextButton(
      onPressed: onTap,
      child: Text(
        text,
        style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ref
      .watch(myPlansProvider)
      .when(
        skipLoadingOnReload: true,
        loading: () => const HueLoading(height: 160),
        error: (e, _) =>
            HueError(error: e, onRetry: () => ref.invalidate(myPlansProvider)),
        data: (all) {
          final country = widget.country;
          final open = [
            for (final p in all)
              if (p.share.role != 'viewer' &&
                  p.buildsTrip.isEmpty &&
                  (p.isCurrent() || p.id == widget.trip))
                p,
          ];
          final there = [
            for (final p in open)
              if (country.isEmpty || p.goesTo(country) || p.id == widget.trip)
                p,
          ];
          final trips = _others
              ? [
                  ...there,
                  for (final p in open)
                    if (!there.contains(p)) p,
                ]
              : there;
          final more = open.length - trips.length;
          final others = more > 0
              ? _link(
                  more == 1
                      ? 'Show my other trip'
                      : 'Show my $more other trips',
                  () => setState(() => _others = true),
                )
              : null;
          final fresh = country.isEmpty || widget.trip.isNotEmpty
              ? null
              : _link('New trip to $country instead', _newTrip);
          if (trips.isEmpty) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  country.isEmpty
                      ? 'You have no trip coming up. Plan one, and you can add ${widget.places.length == 1 ? 'it' : 'them'} right after.'
                      : 'You have no trip to $country yet. Plan one, and you can add ${widget.places.length == 1 ? 'it' : 'them'} right after.',
                  style: Hue.body(14, color: Hue.muted, height: 1.4),
                ),
                const SizedBox(height: 14),
                HueButton(
                  country.isEmpty ? 'Plan a trip' : 'Plan a trip to $country',
                  icon: Icons.add_rounded,
                  onPressed: _newTrip,
                ),
                ?others,
              ],
            );
          }
          final kept = widget.kept;
          final town = (kept?.city ?? '').toLowerCase();
          bool inTown(String place) => place.toLowerCase() == town;
          if (!trips.any((p) => p.id == _trip)) {
            _trip =
                (trips.where((p) => p.places.any(inTown)).firstOrNull ??
                        trips.first)
                    .id;
          }
          final plan = ref.watch(planProvider(_trip));
          final days = plan.value?.days ?? const [];
          _day = _picked > 0
              ? _picked
              : days.where((d) => inTown(d.place)).firstOrNull?.n ?? 1;
          if (kept?.category == 'stay') {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final p in trips.take(6))
                  _TripChoice(
                    plan: p,
                    selected: p.id == _trip,
                    onTap: () => setState(() => _trip = p.id),
                  ),
                if (plan.hasValue && openNights(plan.requireValue).isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Every night of this trip has a stay.',
                    style: Hue.body(14, color: Hue.muted),
                  ),
                ],
                const SizedBox(height: 14),
                HueButton(
                  'Pick the nights',
                  icon: Icons.hotel_rounded,
                  onPressed:
                      !plan.hasValue || openNights(plan.requireValue).isEmpty
                      ? null
                      : () => addStay(
                          context,
                          ref,
                          _trip,
                          keptCard(kept!),
                          day: _day,
                          open: true,
                          onAdded: () => Navigator.of(context).pop(),
                        ),
                ),
                ?others,
                ?fresh,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final p in trips.take(6))
                _TripChoice(
                  plan: p,
                  selected: p.id == _trip,
                  onTap: () => setState(() {
                    _trip = p.id;
                    _picked = 0;
                  }),
                ),
              const SizedBox(height: 12),
              plan.when(
                skipLoadingOnReload: true,
                loading: () => const HueLoading(height: 56),
                error: (e, _) => HueError(
                  error: e,
                  onRetry: () => ref.invalidate(planProvider(_trip)),
                ),
                data: (v) => HueDayPicker(
                  days: planDayOptions(v.days),
                  value: _day,
                  onChanged: (n) => setState(() => _picked = n),
                ),
              ),
              const SizedBox(height: 14),
              HueButton(
                'Add to day $_day',
                busy: _busy,
                onPressed: plan.hasValue ? _add : null,
              ),
              ?others,
              ?fresh,
            ],
          );
        },
      );
}

class _TripChoice extends StatelessWidget {
  const _TripChoice({
    required this.plan,
    required this.selected,
    required this.onTap,
  });
  final PlanSummary plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 48, height: 48, child: StockArt(plan.cover)),
      ),
      title: Text(plan.title, style: Hue.body(15, weight: FontWeight.w700)),
      subtitle: Text(plan.dateRange, style: Hue.body(13, color: Hue.muted)),
      trailing: HueTick(done: selected, color: Hue.green, offColor: Hue.muted),
      onTap: onTap,
    ),
  );
}
