import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/content_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/short_ad.dart';
import '../creators/creator_marks.dart' show SocialMark;
import 'book_with.dart';
import 'plan_extras.dart' show openExternal;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart' show dayCount;
import 'pro.dart';
import 'traveler_tabs.dart' show openTemplate;
import 'trip_reels.dart';
import 'instagram_stage.dart';
import 'youtube_stage.dart';

/// An ad between videos: one we were paid for, a partner's tours in the
/// country on screen, or our own Pro.
sealed class WatchAd {
  const WatchAd();
}

class PaidAd extends WatchAd {
  const PaidAd(this.ad);
  final ShortAd ad;
}

class TourAd extends WatchAd {
  const TourAd(this.thing, this.link, this.country);
  final ThingToDo thing;
  final BookingLink link;
  final String country;
}

class ProAd extends WatchAd {
  const ProAd();
}

/// Videos with one ad after every three.
const videosPerAd = 3;

List<Object> watchFeed(List<TripReel> reels, List<WatchAd> ads) => [
  for (final (i, r) in reels.indexed) ...[
    r,
    if (ads.isNotEmpty && (i + 1) % videosPerAd == 0)
      ads[(i ~/ videosPerAd) % ads.length],
  ],
];

/// Paid ads first, then tours that earn us something, and Pro in between.
List<WatchAd> watchAds({
  required List<ShortAd> paid,
  required List<ThingToDo> things,
  required String country,
}) {
  final tours = [
    for (final t in things)
      if (t.bookAt.where((l) => l.affiliate).firstOrNull case final link?)
        TourAd(t, link, country),
  ];
  return [
    for (final a in paid) PaidAd(a),
    ...tours.take(1),
    const ProAd(),
    ...tours.skip(1).take(4),
  ];
}

typedef WatchAsk = ({String country, String start});

/// What to swipe through, worked out once, so nothing moves while they watch.
final watchFeedProvider = FutureProvider.autoDispose
    .family<List<Object>, WatchAsk>((ref, ask) async {
      final repo = ref.watch(plannerRepositoryProvider);
      var reels = await ref.watch(tripReelsProvider(ask.country).future);
      if (reels.isEmpty && ask.country.isNotEmpty) {
        reels = await ref.watch(tripReelsProvider('').future);
      }
      if (reels.isEmpty) return const [];
      final at = reels.indexWhere((r) => r.id == ask.start);
      if (at > 0) reels = [...reels.skip(at), ...reels.take(at)];

      // An ad that does not come is no reason to wait for a video.
      Future<List<T>> extra<T>(Future<List<T>> call) => call
          .timeout(const Duration(seconds: 4))
          .catchError((Object _) => <T>[]);
      final country = ask.country.isEmpty
          ? reels.first.trip.country
          : ask.country;
      // Listened to, so it finishes; not watched, so the videos stay put.
      ref.listen(proProvider, (_, _) {});
      final pro = ref
          .read(proProvider.future)
          .timeout(const Duration(seconds: 4))
          .catchError((Object _) => const ProView());
      final paid = extra(ref.read(contentRepositoryProvider).publishedAds());
      final things = extra(repo.thingsToDo(country));
      if ((await pro).noAds) return reels;
      return watchFeed(
        reels,
        watchAds(paid: await paid, things: await things, country: country),
      );
    }, retry: (_, _) => null);

String watchPath({String country = '', String start = ''}) => Uri(
  path: '/watch',
  queryParameters: {
    if (country.isNotEmpty) 'country': country,
    if (start.isNotEmpty) 'start': start,
  },
).toString();

/// Creators' videos, one full screen at a time. Swipe up for the next; every
/// video leads to its itinerary.
class WatchScreen extends ConsumerStatefulWidget {
  const WatchScreen({super.key, this.country = '', this.start = ''});

  /// Only trips there. Empty: all of them.
  final String country;

  /// The video that was tapped.
  final String start;

  @override
  ConsumerState<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends ConsumerState<WatchScreen> {
  final _pages = PageController();
  final _live = ValueNotifier(false);
  final _counted = <String>{};
  final _broken = <String>{};
  int _at = 0;

  /// They tapped a video to get here, so it speaks.
  bool _sound = true;
  bool _paused = false;

  /// Asked to play by someone whose phone keeps things still.
  bool _wanted = false;

  @override
  void dispose() {
    _live.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _count(TripReel reel, String what) {
    if (!_counted.add('${reel.id}$what')) return;
    // Nobody waits for this, and a miss does not matter.
    unawaited(
      ref
          .read(plannerRepositoryProvider)
          .reelSeen(reel.id, what)
          .catchError((_) {}),
    );
  }

  void _back() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(
      watchFeedProvider((country: widget.country, start: widget.start)),
    );
    // Off while another page covers this one.
    _live.value = TickerMode.valuesOf(context).enabled;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: feed.when(
          skipLoadingOnReload: true,
          loading: () => _empty(const CircularProgressIndicator()),
          error: (e, _) => _empty(
            _Words(
              hueError(e),
              action: 'Try again',
              onTap: () {
                ref.invalidate(tripReelsProvider);
                ref.invalidate(watchFeedProvider);
              },
            ),
          ),
          data: (list) => list.isEmpty
              ? _empty(
                  _Words(
                    'No videos here yet.',
                    action: 'Go back',
                    onTap: _back,
                  ),
                )
              : PageView.builder(
                  controller: _pages,
                  scrollDirection: Axis.vertical,
                  // The next video gets ready, so it starts at once.
                  allowImplicitScrolling: true,
                  itemCount: list.length,
                  onPageChanged: (i) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _at = i;
                      _paused = false;
                    });
                  },
                  itemBuilder: (_, i) => switch (list[i]) {
                    final TripReel r => _video(r, i),
                    final WatchAd ad => _AdPage(ad: ad, onBack: _back),
                    _ => const SizedBox.shrink(),
                  },
                ),
        ),
      ),
    );
  }

  Widget _empty(Widget child) => SafeArea(
    child: Column(
      children: [
        _Bar(onBack: _back),
        Expanded(child: Center(child: child)),
      ],
    ),
  );

  Widget _video(TripReel reel, int i) {
    final still = MediaQuery.disableAnimationsOf(context) && !_wanted;
    final on = i == _at;
    return _VideoPage(
      key: ValueKey(reel.id),
      reel: reel,
      load: (i - _at).abs() <= 1 && !_broken.contains(reel.id),
      on: on,
      live: _live,
      play: on && !_paused && !still,
      paused: on && (_paused || still),
      sound: _sound,
      onBack: _back,
      onSound: () => setState(() => _sound = !_sound),
      onPause: () => setState(() {
        if (still) {
          _wanted = true;
          _paused = false;
        } else {
          _paused = !_paused;
        }
      }),
      onPlayed: () => _count(reel, 'play'),
      onBroken: () => setState(() => _broken.add(reel.id)),
      onTrip: () {
        _count(reel, 'open');
        openTemplate(context, reel.trip);
      },
    );
  }
}

class _VideoPage extends StatelessWidget {
  const _VideoPage({
    super.key,
    required this.reel,
    required this.load,
    required this.on,
    required this.live,
    required this.play,
    required this.paused,
    required this.sound,
    required this.onBack,
    required this.onSound,
    required this.onPause,
    required this.onPlayed,
    required this.onBroken,
    required this.onTrip,
  });
  final TripReel reel;
  final bool load;

  /// The one in sight.
  final bool on;
  final ValueListenable<bool> live;
  final bool play;
  final bool paused;
  final bool sound;
  final VoidCallback onBack;
  final VoidCallback onSound;
  final VoidCallback onPause;
  final VoidCallback onPlayed;
  final VoidCallback onBroken;
  final VoidCallback onTrip;

  @override
  Widget build(BuildContext context) {
    final trip = reel.trip;
    final cover = StockArt(
      reel.poster.isEmpty ? trip.cover : reel.poster,
      fallback: StockArt(trip.cover),
    );
    if (reel.source == 'youtube' && load && !kIsWeb) {
      // YouTube's own player, with nothing laid over it: ours goes around it.
      return SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Bar(onBack: onBack, sound: sound, onSound: onSound),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 200),
                child: YoutubeStage(
                  videoId: reel.videoId,
                  live: live,
                  play: play,
                  sound: sound,
                  onPlayed: onPlayed,
                  onDone: () {},
                  onBroken: onBroken,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: _Info(reel: reel, onTrip: onTrip),
            ),
          ],
        ),
      );
    }
    if (reel.source == 'instagram' && load && !kIsWeb) {
      // Instagram's own player, whole and with nothing laid over it. Only
      // while it is in sight, because taking it away is how it stops.
      return SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Bar(onBack: onBack),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: live,
                builder: (_, live, _) => on && live
                    ? Consumer(
                        builder: (_, ref, _) => ref.watch(
                          instagramStageProvider,
                        )(reel.url, onBroken),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: _Info(reel: reel, onTrip: onTrip),
            ),
          ],
        ),
      );
    }
    final plays = reel.source == 'upload' && load;
    return Stack(
      fit: StackFit.expand,
      children: [
        cover,
        if (plays)
          ReelVideo(
            url: reel.url,
            live: live,
            play: play,
            sound: sound,
            loop: true,
            onPlayed: onPlayed,
            onDone: () {},
            onBroken: onBroken,
          ),
        Semantics(
          button: plays,
          label: plays ? (paused ? 'Play' : 'Pause') : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: plays ? onPause : null,
            child: Center(
              child: AnimatedOpacity(
                opacity: plays && paused ? 1 : 0,
                duration: HueMotion.of(context, HueMotion.soft),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0x9912232A),
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 76,
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 44,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const _Shade(),
        if (reel.source != 'upload') Center(child: WatchThere(reel)),
        SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Bar(
                onBack: onBack,
                sound: plays ? sound : null,
                onSound: onSound,
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _Info(reel: reel, onTrip: onTrip),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Dark at both ends, so white words can be read on any video.
class _Shade extends StatelessWidget {
  const _Shade();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x8012232A),
            Color(0x0012232A),
            Color(0x0012232A),
            Color(0xE612232A),
          ],
          stops: [0, 0.18, 0.5, 1],
        ),
      ),
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.onBack, this.sound, this.onSound});
  final VoidCallback onBack;

  /// Null: nothing here makes a sound.
  final bool? sound;
  final VoidCallback? onSound;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
    child: Row(
      children: [
        ReelButton(
          icon: Icons.arrow_back_ios_new_rounded,
          label: 'Back',
          onTap: onBack,
        ),
        const Spacer(),
        if (sound != null)
          ReelButton(
            icon: sound! ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            label: sound! ? 'Turn sound off' : 'Turn sound on',
            onTap: onSound!,
          ),
      ],
    ),
  );
}

/// Who made it, what it is, and the itinerary behind it.
class _Info extends StatelessWidget {
  const _Info({required this.reel, required this.onTrip});
  final TripReel reel;
  final VoidCallback onTrip;

  @override
  Widget build(BuildContext context) {
    final trip = reel.trip;
    final by = trip.creator;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: InkWell(
                onTap: by == null
                    ? null
                    : () => context.push('/u/${by.username}'),
                borderRadius: BorderRadius.circular(99),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HueAvatar(
                      name: by?.displayName ?? 'Travelhues',
                      image: by?.avatarUrl ?? '',
                      size: 40,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        by?.displayName ?? 'Travelhues',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(
                          15,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (reel.sample) ...[
              const SizedBox(width: 10),
              const HueBadge('Sample'),
            ],
          ],
        ),
        if (reel.caption.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            reel.caption,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Hue.body(15, color: Colors.white, height: 1.4),
          ),
        ],
        if (reel.instagram.isNotEmpty) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => openExternal(context, reel.instagram),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              icon: const SocialMark(
                'instagram',
                size: 20,
                color: Colors.white,
              ),
              label: Text(
                'See it on Instagram',
                style: Hue.body(
                  14,
                  weight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        HueCard(
          padding: const EdgeInsets.all(10),
          onTap: onTrip,
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: 56,
                  child: StockArt(trip.cover),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trip.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(
                        14,
                        weight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${dayCount(trip.days)} · ${trip.where.isEmpty ? trip.country : trip.where}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(12, color: Hue.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: Hue.brand,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Itinerary',
                  style: Hue.body(
                    13,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Words extends StatelessWidget {
  const _Words(this.text, {required this.action, required this.onTap});
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: Hue.body(16, color: Colors.white, height: 1.5),
        ),
        const SizedBox(height: 16),
        HueButton(action, onPressed: onTap),
      ],
    ),
  );
}

/// One ad, always named as one, and never in the way: the next swipe is a
/// video again.
class _AdPage extends ConsumerWidget {
  const _AdPage({required this.ad, required this.onBack});
  final WatchAd ad;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ad) {
    PaidAd(:final ad) => _page(
      art: ad.imageUrl.isEmpty ? 'dunes' : ad.imageUrl,
      label: 'Ad · ${ad.partnerName}',
      title: ad.headline,
      sub: ad.body,
      action: ad.ctaLabel,
      onTap: () => ad.isInternal
          ? context.push(ad.ctaUrl)
          : openExternal(context, ad.ctaUrl),
    ),
    TourAd(:final thing, :final link, :final country) => _page(
      art: StockArt.forPlace('${thing.place} $country'),
      label: 'Ad · ${link.partner}',
      title: thing.title,
      sub: 'In ${thing.place}. See dates, prices and reviews on their site.',
      action: 'Open ${link.partner}',
      onTap: () => openPartner(context, ref, link, surface: 'watch'),
      note: partnerDisclosure,
    ),
    ProAd() => _page(
      art: 'dunes',
      label: 'Travelhues Pro',
      title: 'Watch without ads',
      sub: 'And plans that learn from creators’ trips, with twice the questions to Niya.',
      action: 'See what is in Pro',
      onTap: () => showProSheet(
        context,
        why: 'No ads between videos, and better plans from Niya.',
      ),
    ),
  };

  Widget _page({
    required String art,
    required String label,
    required String title,
    required String sub,
    required String action,
    required VoidCallback onTap,
    String note = '',
  }) => Stack(
    fit: StackFit.expand,
    children: [
      StockArt(art, fallback: const StockArt('dunes')),
      const _Shade(),
      SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Bar(onBack: onBack),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: HueBadge(label),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: Hue.display(26, color: Colors.white, height: 1.15),
                  ),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      sub,
                      style: Hue.body(15, color: Colors.white, height: 1.45),
                    ),
                  ],
                  const SizedBox(height: 18),
                  HueButton(action, onPressed: onTap),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      note,
                      style: Hue.body(
                        12,
                        color: const Color(0xDDFFFFFF),
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Swipe up for the next video',
                          style: Hue.body(13, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
