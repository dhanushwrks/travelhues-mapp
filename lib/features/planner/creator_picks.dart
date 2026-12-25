import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart' show dayCount;
import 'trip_reels.dart';
import 'watch_screen.dart' show watchPath;

/// Creators' trips to a country: those with a video, then the rest.
typedef CreatorPicks = ({List<TripReel> reels, List<TripCard> trips});

final creatorPicksProvider = FutureProvider.family<CreatorPicks, String>((
  ref,
  country,
) async {
  final repo = ref.watch(plannerRepositoryProvider);
  final videos = ref
      .watch(tripReelsProvider(country).future)
      .catchError((Object _) => const <TripReel>[]);
  final all = repo
      .catalog((country: country, source: '', mood: '', q: ''))
      .catchError((Object _) => const <TripCard>[]);
  final reels = await videos;
  final shown = {for (final r in reels) r.trip.id};
  return (
    reels: reels,
    trips: [
      for (final t in await all)
        if (t.byCreator && !shown.contains(t.id)) t,
    ],
  );
}, retry: (_, _) => null);

/// Countries it came up for by itself, so it does so only once.
final picksShownProvider = Provider<Set<String>>((_) => {});

/// Creators' trips there, once they said when they go. Comes back after a
/// video or a trip was looked at, until they choose to plan their own.
Future<void> offerCreatorPicks(
  BuildContext context,
  WidgetRef ref,
  String country, {
  bool asked = false,
}) async {
  if (country.isEmpty) return;
  final shown = ref.read(picksShownProvider);
  if (!asked && shown.contains(country)) return;
  final CreatorPicks picks;
  try {
    picks = await ref
        .read(creatorPicksProvider(country).future)
        // Planning never waits for an extra.
        .timeout(Duration(seconds: asked ? 10 : 2));
  } catch (_) {
    return;
  }
  if (picks.reels.isEmpty && picks.trips.isEmpty) return;
  shown.add(country);
  while (true) {
    if (!context.mounted) return;
    final to = await showHueSheet<String>(
      context,
      title: '$country, by creators',
      sub: 'Watch a creator’s trip and take it, or plan your own',
      builder: (_, _) => _Picks(picks: picks, country: country),
      footer: (sheet) => HueButton(
        'Plan my own',
        secondary: true,
        onPressed: () => Navigator.of(sheet).pop(),
      ),
    );
    if (to == null || !context.mounted) return;
    await context.push(to);
  }
}

class _Picks extends StatefulWidget {
  const _Picks({required this.picks, required this.country});
  final CreatorPicks picks;
  final String country;

  @override
  State<_Picks> createState() => _PicksState();
}

class _PicksState extends State<_Picks> {
  static const _width = 152.0;
  static const _gap = 12.0;
  final _scroll = ScrollController();
  final _live = ValueNotifier(true);
  final _broken = <String>{};
  int _at = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final at = (_scroll.offset / (_width + _gap)).round();
      if (at != _at) setState(() => _at = at);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _live.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (:reels, :trips) = widget.picks;
    final still = MediaQuery.disableAnimationsOf(context);
    void go(String to) => Navigator.of(context).pop(to);
    return SizedBox(
      height: _width * 16 / 9,
      child: ListView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          for (final (i, r) in reels.indexed)
            _card(
              trip: r.trip,
              onTap: () => go(watchPath(country: widget.country, start: r.id)),
              art: r.poster.isEmpty ? r.trip.cover : r.poster,
              video: true,
              sample: r.sample,
              // Only the first one in sight plays, without sound.
              film:
                  i != _at ||
                      still ||
                      r.source != 'upload' ||
                      _broken.contains(r.id)
                  ? null
                  : ReelVideo(
                      key: ValueKey(r.id),
                      url: r.url,
                      live: _live,
                      play: true,
                      sound: false,
                      loop: true,
                      onPlayed: () {},
                      onDone: () {},
                      onBroken: () => setState(() => _broken.add(r.id)),
                    ),
            ),
          for (final t in trips)
            _card(trip: t, onTap: () => go('/t/${t.id}'), art: t.cover),
        ],
      ),
    );
  }

  Widget _card({
    required TripCard trip,
    required VoidCallback onTap,
    required String art,
    bool video = false,
    bool sample = false,
    Widget? film,
  }) => Padding(
    padding: const EdgeInsets.only(right: _gap),
    child: Semantics(
      button: true,
      label:
          '${video ? 'Video' : 'Trip'} by ${trip.creator?.displayName ?? ''}: ${trip.title}',
      excludeSemantics: true,
      child: SizedBox(
        width: _width,
        child: Material(
          color: Hue.sand,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              StockArt(art, fallback: StockArt(trip.cover)),
              ?film,
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x0012232A), Color(0xD912232A)],
                    stops: [0.45, 1],
                  ),
                ),
              ),
              if (sample)
                const Positioned(left: 10, top: 10, child: HueBadge('Sample')),
              if (video)
                const Positioned(
                  right: 10,
                  top: 10,
                  child: Icon(
                    Icons.play_circle_fill_rounded,
                    size: 30,
                    color: Colors.white,
                  ),
                ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trip.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(
                        15,
                        weight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${dayCount(trip.days)} by ${trip.creator?.first ?? 'a creator'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(12, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Opens the same again, on the page where the trip is planned.
class CreatorPicksRow extends ConsumerWidget {
  const CreatorPicksRow({super.key, required this.country});
  final String country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picks = ref.watch(creatorPicksProvider(country)).asData?.value;
    if (picks == null || (picks.reels.isEmpty && picks.trips.isEmpty)) {
      return const SizedBox.shrink();
    }
    final videos = picks.reels.length;
    final trips = videos + picks.trips.length;
    return HueCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      onTap: () => offerCreatorPicks(context, ref, country, asked: true),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 52,
              height: 64,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  StockArt(
                    videos > 0
                        ? picks.reels.first.trip.cover
                        : picks.trips.first.cover,
                  ),
                  if (videos > 0)
                    const Icon(
                      Icons.play_circle_fill_rounded,
                      size: 26,
                      color: Colors.white,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Creators’ trips to $country',
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (videos > 0)
                      '$videos ${videos == 1 ? 'video' : 'videos'}',
                    '$trips ${trips == 1 ? 'itinerary' : 'itineraries'} to take',
                  ].join(' · '),
                  style: Hue.body(13, color: Hue.muted),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: Hue.muted),
        ],
      ),
    );
  }
}
