import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/planner_models.dart';
import '../planner/planner_widgets.dart' show dayCount;
import '../planner/trip_reels.dart';
import '../planner/watch_screen.dart' show watchPath;

/// Three creators' videos as one picture: the tall one plays without sound,
/// the others wait. Each opens full screen, with its itinerary.
class WatchBlock extends StatefulWidget {
  const WatchBlock({super.key, required this.reels, this.country = ''});
  final List<TripReel> reels;
  final String country;

  @override
  State<WatchBlock> createState() => _WatchBlockState();
}

class _WatchBlockState extends State<WatchBlock> {
  final _live = ValueNotifier(false);
  final _broken = <String>{};
  ScrollPosition? _page;
  bool _asked = false;
  bool _seen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page?.removeListener(_look);
    _page = Scrollable.maybeOf(context)?.position;
    _page?.addListener(_look);
    _look();
  }

  @override
  void dispose() {
    _page?.removeListener(_look);
    _live.dispose();
    super.dispose();
  }

  /// Plays only while its middle is on the screen and nothing covers it.
  void _look() {
    if (_asked) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asked = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final middle = box.localToGlobal(Offset(0, box.size.height / 2)).dy;
      final on =
          middle > 60 &&
          middle < MediaQuery.sizeOf(context).height - 60 &&
          TickerMode.valuesOf(context).enabled;
      _live.value = on;
      if (on && !_seen) setState(() => _seen = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reels = widget.reels;
    // Covered by another page or back again.
    TickerMode.valuesOf(context);
    final first = reels.first;
    final rest = reels.skip(1).take(2).toList();
    final plays =
        _seen &&
        first.source == 'upload' &&
        !_broken.contains(first.id) &&
        !MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader(
          'See it before you go',
          action: 'Watch all',
          onAction: () => context.push(watchPath(country: widget.country)),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, limits) {
            final tall = (limits.maxWidth * 0.96).clamp(300.0, 420.0);
            return SizedBox(
              height: tall,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: _tile(
                      first,
                      large: true,
                      film: plays
                          ? ReelVideo(
                              key: ValueKey(first.id),
                              url: first.url,
                              live: _live,
                              play: true,
                              sound: false,
                              loop: true,
                              onPlayed: () {},
                              onDone: () {},
                              onBroken: () =>
                                  setState(() => _broken.add(first.id)),
                            )
                          : null,
                    ),
                  ),
                  if (rest.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          for (final (i, r) in rest.indexed) ...[
                            if (i > 0) const SizedBox(height: 10),
                            Expanded(child: _tile(r)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _tile(TripReel reel, {bool large = false, Widget? film}) {
    final trip = reel.trip;
    final by = trip.creator?.first ?? '';
    return Semantics(
      button: true,
      label: 'Video for the trip ${trip.title}${by.isEmpty ? '' : ' by $by'}',
      excludeSemantics: true,
      child: Material(
        color: Hue.sand,
        borderRadius: BorderRadius.circular(large ? 24 : 20),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            StockArt(
              reel.poster.isEmpty ? trip.cover : reel.poster,
              fallback: StockArt(trip.cover),
            ),
            ?film,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x0012232A), Color(0xD912232A)],
                  stops: [0.4, 1],
                ),
              ),
            ),
            if (reel.sample)
              const Positioned(left: 10, top: 10, child: HueBadge('Sample')),
            Positioned(
              right: 10,
              top: 10,
              child: Icon(
                Icons.play_circle_fill_rounded,
                size: large ? 34 : 26,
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
                    maxLines: large ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: large
                        ? Hue.display(20, color: Colors.white, height: 1.15)
                        : Hue.body(
                            13,
                            weight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.25,
                          ),
                  ),
                  if (large) ...[
                    const SizedBox(height: 6),
                    Text(
                      [
                        dayCount(trip.days),
                        if (by.isNotEmpty) 'by $by',
                      ].join(' '),
                      style: Hue.body(13, color: Colors.white),
                    ),
                  ],
                ],
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => context.push(
                  watchPath(country: widget.country, start: reel.id),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
