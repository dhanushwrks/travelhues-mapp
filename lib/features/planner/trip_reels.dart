import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_client.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart' show dayCount;
import 'traveler_tabs.dart' show openTemplate;
import 'watch_screen.dart' show watchPath;
import 'youtube_stage.dart';

/// Videos of trips to one country, or of all of them for ''.
final tripReelsProvider = FutureProvider.family<List<TripReel>, String>(
  (ref, country) => ref.watch(plannerRepositoryProvider).reels(country),
  retry: (_, _) => null,
);

/// Creators' short videos, playing one after the other, side by side. Silent
/// until someone turns the sound on. A tap opens it full screen, the line under
/// it the creator's trip.
///
/// Only the one in the middle plays, and only while it is on the screen.
class TripReels extends ConsumerStatefulWidget {
  const TripReels({
    super.key,
    required this.reels,
    this.title = 'Watch, then go',
    this.sub = 'Short videos from creators. Each one is a trip you can take.',
    this.country = '',
  });
  final List<TripReel> reels;
  final String title;
  final String sub;

  /// What to swipe on through, full screen.
  final String country;

  @override
  ConsumerState<TripReels> createState() => _TripReelsState();
}

class _TripReelsState extends ConsumerState<TripReels>
    with AutomaticKeepAliveClientMixin {
  static const _share = 0.64;

  /// The row has no end: after the last video comes the first again. It opens
  /// far enough along to be swiped back too.
  late int _at = widget.reels.length < 2 ? 0 : widget.reels.length * 500;
  late final _pages = PageController(
    viewportFraction: _share,
    initialPage: _at,
  );
  final _box = GlobalKey();
  final _counted = <String>{};
  final _broken = <String>{};
  ScrollPosition? _page;
  Timer? _still;
  bool _sound = false;
  bool _inView = false;

  /// Off while the row is scrolled away or covered by another page or tab.
  /// Told to the players directly: out of sight they are not laid out, so a
  /// rebuild from here would not reach them.
  final _live = ValueNotifier(false);
  bool _started = false;
  bool _asked = false;
  bool _paused = false;
  bool _touching = false;

  /// The video last touched.
  int? _held;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page?.removeListener(_scrolled);
    _page = Scrollable.maybeOf(context)?.position;
    _page?.addListener(_scrolled);
    _scrolled();
  }

  @override
  void dispose() {
    _page?.removeListener(_scrolled);
    _still?.cancel();
    _live.dispose();
    _pages.dispose();
    super.dispose();
  }

  /// The page has not moved yet when it says it will: look once it has.
  void _scrolled() {
    if (_asked) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asked = false;
      _look();
    });
  }

  /// Is the middle of the videos on the screen?
  void _look() {
    final box = _box.currentContext?.findRenderObject();
    if (!mounted || box is! RenderBox || !box.attached || !box.hasSize) return;
    final middle = box.localToGlobal(Offset(0, box.size.height / 2)).dy;
    final seen = middle > 60 && middle < MediaQuery.sizeOf(context).height - 90;
    if (seen != _inView) setState(() => _inView = seen);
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

  void _next() {
    if (!mounted || !_pages.hasClients || widget.reels.length < 2) return;
    // Not from under someone's finger, nor while a screen reader reads.
    if (_touching || MediaQuery.accessibleNavigationOf(context)) return;
    _pages.animateToPage(
      _at + 1,
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeInOutCubic,
    );
  }

  void _watch(TripReel reel) =>
      context.push(watchPath(country: widget.country, start: reel.id));

  void _open(TripReel reel) {
    _count(reel, 'open');
    openTemplate(context, reel.trip);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final reels = widget.reels;
    final still = MediaQuery.disableAnimationsOf(context);
    // Off while another tab or page covers this one.
    final shown = _inView && TickerMode.valuesOf(context).enabled;
    _live.value = shown;
    _started |= shown;
    // Nothing to wait for in one that does not play here: move on after a look.
    _still?.cancel();
    final current = reels[_at % reels.length];
    if (shown && !still && !_paused && !_plays(current)) {
      _still = Timer(const Duration(seconds: 6), _next);
    } else if (shown && !still && current.source == 'youtube') {
      // Some run for an hour. Whoever touches the player keeps it.
      _still = Timer(const Duration(seconds: 30), () {
        if (_held != _at) _next();
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader(
          widget.title,
          action: 'Watch all',
          onAction: () => context.push(watchPath(country: widget.country)),
        ),
        Text(widget.sub, style: Hue.body(13, color: Hue.muted, height: 1.4)),
        const SizedBox(height: 14),
        LayoutBuilder(
          key: _box,
          builder: (context, limits) {
            final width = limits.maxWidth * _share - 12;
            final tall = (width * 16 / 9).clamp(300.0, 420.0);
            final strip = 58 * MediaQuery.textScalerOf(context).scale(1);
            return SizedBox(
              height: tall + strip,
              child: Listener(
                onPointerDown: (_) {
                  _touching = true;
                  _held = _at;
                },
                onPointerUp: (_) => _touching = false,
                onPointerCancel: (_) => _touching = false,
                child: PageView.builder(
                  controller: _pages,
                  clipBehavior: Clip.none,
                  itemCount: reels.length < 2 ? 1 : null,
                  onPageChanged: (i) => setState(() {
                    _at = i;
                    _paused = false;
                  }),
                  itemBuilder: (_, i) {
                    final reel = reels[i % reels.length];
                    final on = i == _at;
                    return AnimatedScale(
                      scale: on || still ? 1 : 0.94,
                      duration: const Duration(milliseconds: 260),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: _ReelCard(
                          reel: reel,
                          tall: tall,
                          // The next one gets ready, so it starts at once.
                          load: _started && (on || i == _at + 1),
                          live: _live,
                          play: on && !_paused && (!still || _wanted),
                          paused: _paused || (still && !_wanted),
                          broken: _broken.contains(reel.id),
                          sound: _sound,
                          loop: reels.length < 2,
                          onSound: () => setState(() => _sound = !_sound),
                          onPause: () => setState(() {
                            if (still && !_wanted) {
                              _wanted = true;
                              _paused = false;
                            } else {
                              _paused = !_paused;
                            }
                          }),
                          onPlayed: () => _count(reel, 'play'),
                          onDone: () {
                            if (on) _next();
                          },
                          onBroken: () => setState(() => _broken.add(reel.id)),
                          onWatch: () => _watch(reel),
                          onOpen: () => _open(reel),
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  /// Asked to play by someone whose phone keeps things still.
  bool _wanted = false;

  bool _plays(TripReel reel) =>
      !_broken.contains(reel.id) &&
      (reel.source == 'upload' || (reel.source == 'youtube' && !kIsWeb));
}

class _ReelCard extends StatelessWidget {
  const _ReelCard({
    required this.reel,
    required this.tall,
    required this.load,
    required this.live,
    required this.play,
    required this.paused,
    required this.broken,
    required this.sound,
    required this.loop,
    required this.onSound,
    required this.onPause,
    required this.onPlayed,
    required this.onDone,
    required this.onBroken,
    required this.onWatch,
    required this.onOpen,
  });

  final TripReel reel;
  final double tall;
  final bool load;
  final ValueListenable<bool> live;
  final bool play;
  final bool paused;
  final bool broken;
  final bool sound;
  final bool loop;
  final VoidCallback onSound;
  final VoidCallback onPause;
  final VoidCallback onPlayed;
  final VoidCallback onDone;
  final VoidCallback onBroken;

  /// Full screen.
  final VoidCallback onWatch;

  /// The trip.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final trip = reel.trip;
    final by = trip.creator?.displayName ?? '';
    final cover = StockArt(
      reel.poster.isEmpty ? trip.cover : reel.poster,
      fallback: StockArt(trip.cover),
    );
    final tube = reel.source == 'youtube' && load && !broken && !kIsWeb;
    return Semantics(
      container: true,
      label: 'Video by $by for the trip ${trip.title}',
      child: Material(
        color: Hue.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: Hue.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: tall,
              child: tube
                  // YouTube's own player, with nothing laid over it.
                  ? ColoredBox(
                      color: Colors.black,
                      child: YoutubeStage(
                        videoId: reel.videoId,
                        live: live,
                        play: play,
                        sound: sound,
                        onPlayed: onPlayed,
                        onDone: onDone,
                        onBroken: onBroken,
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        cover,
                        if (reel.source == 'upload' && load && !broken)
                          ReelVideo(
                            url: reel.url,
                            live: live,
                            play: play,
                            sound: sound,
                            loop: loop,
                            onPlayed: onPlayed,
                            onDone: onDone,
                            onBroken: onBroken,
                          ),
                        if (reel.caption.isNotEmpty) _Caption(reel.caption),
                        Positioned.fill(
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(onTap: onWatch),
                          ),
                        ),
                        if (reel.sample)
                          const Positioned(
                            left: 10,
                            top: 10,
                            child: HueBadge('Sample'),
                          ),
                        if (reel.source == 'upload' && !broken)
                          Positioned(
                            right: 4,
                            top: 4,
                            child: Column(
                              children: [
                                ReelButton(
                                  icon: sound
                                      ? Icons.volume_up_rounded
                                      : Icons.volume_off_rounded,
                                  label: sound
                                      ? 'Turn sound off'
                                      : 'Turn sound on',
                                  onTap: onSound,
                                ),
                                ReelButton(
                                  icon: paused
                                      ? Icons.play_arrow_rounded
                                      : Icons.pause_rounded,
                                  label: paused ? 'Play' : 'Pause',
                                  onTap: onPause,
                                ),
                              ],
                            ),
                          ),
                        if (reel.source != 'upload')
                          Positioned(
                            left: 10,
                            right: 10,
                            top: 10,
                            child: Align(
                              alignment: Alignment.topRight,
                              child: reel.source == 'instagram' && !kIsWeb
                                  ? WatchHere(onTap: onWatch)
                                  : WatchThere(reel),
                            ),
                          ),
                      ],
                    ),
            ),
            Expanded(
              child: InkWell(
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
                  child: Row(
                    children: [
                      HueAvatar(
                        name: by,
                        image: trip.creator?.avatarUrl ?? '',
                        size: 32,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              trip.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(13, weight: FontWeight.w700),
                            ),
                            Text(
                              '${dayCount(trip.days)} by ${trip.creator?.first ?? by}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(12, color: Hue.muted),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: Hue.link,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 36, 12, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x0012232A), Color(0xCC12232A)],
        ),
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Hue.body(
          14,
          weight: FontWeight.w600,
          color: Colors.white,
          height: 1.3,
        ),
      ),
    ),
  );
}

/// A round button over a video.
class ReelButton extends StatelessWidget {
  const ReelButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: () {
      HapticFeedback.selectionClick();
      onTap();
    },
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
    icon: DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0x9912232A),
        shape: BoxShape.circle,
      ),
      child: SizedBox.square(
        dimension: 32,
        child: Icon(icon, size: 18, color: Colors.white),
      ),
    ),
  );
}

/// Instagram's player is too wide for a card and waits for a tap, so a reel
/// plays full screen.
class WatchHere extends StatelessWidget {
  const WatchHere({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Hue.white,
    shape: const StadiumBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow_rounded, size: 20, color: Hue.link),
            const SizedBox(width: 4),
            Text(
              'Watch the reel',
              style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The way out, when their player cannot show it here.
class WatchThere extends StatelessWidget {
  const WatchThere(this.reel, {super.key});
  final TripReel reel;

  @override
  Widget build(BuildContext context) => Material(
    color: Hue.white,
    shape: const StadiumBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () =>
          launchUrl(Uri.parse(reel.url), mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Text(
          reel.source == 'youtube' ? 'Watch on YouTube' : 'Watch on Instagram',
          style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
        ),
      ),
    ),
  );
}

/// A video a creator uploaded, filling the card.
class ReelVideo extends StatefulWidget {
  const ReelVideo({
    super.key,
    required this.url,
    required this.live,
    required this.play,
    required this.sound,
    required this.loop,
    required this.onPlayed,
    required this.onDone,
    required this.onBroken,
  });
  final String url;
  final ValueListenable<bool> live;
  final bool play;
  final bool sound;
  final bool loop;
  final VoidCallback onPlayed;
  final VoidCallback onDone;
  final VoidCallback onBroken;

  @override
  State<ReelVideo> createState() => _ReelVideoState();
}

class _ReelVideoState extends State<ReelVideo> {
  late final VideoPlayerController _video;
  bool _ready = false;
  bool _done = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _video = VideoPlayerController.networkUrl(
      Uri.parse(mediaUrl(widget.url)),
      // Music in another app goes on while this is silent.
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    )..addListener(_tick);
    widget.live.addListener(_apply);
    _start();
  }

  Future<void> _start() async {
    try {
      await _video.initialize();
      if (!mounted) return;
      await _video.setLooping(widget.loop);
      await _video.setVolume(widget.sound ? 1 : 0);
      if (!mounted) return;
      setState(() => _ready = true);
      _apply();
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    if (_failed || !mounted) return;
    _failed = true;
    widget.onBroken();
  }

  void _tick() {
    final v = _video.value;
    if (v.hasError) return _fail();
    if (v.isPlaying && v.position >= const Duration(seconds: 3)) {
      widget.onPlayed();
    }
    if (v.isCompleted && !_done && !widget.loop) {
      _done = true;
      widget.onPlayed();
      widget.onDone();
    }
  }

  bool _playing = false;

  @override
  void didUpdateWidget(ReelVideo old) {
    super.didUpdateWidget(old);
    if (_ready && widget.sound != old.sound) {
      _video.setVolume(widget.sound ? 1 : 0);
    }
    _apply();
  }

  void _apply() {
    final play = widget.play && widget.live.value;
    if (!_ready || play == _playing) return;
    _playing = play;
    if (!play) {
      _video.pause();
      return;
    }
    if (_done) {
      _done = false;
      _video.seekTo(Duration.zero);
    }
    _video.play();
  }

  @override
  void dispose() {
    widget.live.removeListener(_apply);
    // Quiet at once: letting go of the player takes a moment.
    if (_playing) _video.pause();
    _video
      ..removeListener(_tick)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _ready ? 1 : 0,
    duration: const Duration(milliseconds: 220),
    child: !_ready
        ? const SizedBox.expand()
        // A hair larger than the card: some phones draw a green line along
        // the edge of a video. Cut off here, or it shows on the page before.
        : ClipRect(
            child: Transform.scale(
              scale: 1.015,
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _video.value.size.width,
                  height: _video.value.size.height,
                  child: VideoPlayer(_video),
                ),
              ),
            ),
          ),
  );
}
