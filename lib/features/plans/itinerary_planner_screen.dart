import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/itinerary.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/route_map.dart';
import '../../shared/widgets/spot_sheet.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/purchase.dart';

final itineraryPlannerProvider = FutureProvider.autoDispose
    .family<
      ({Story story, ItineraryDetail itinerary})?,
      ({String story, String plan})
    >((ref, ids) {
      return ref
          .watch(contentRepositoryProvider)
          .loadItinerary(ids.story, ids.plan);
    });

class ItineraryPlannerScreen extends ConsumerStatefulWidget {
  const ItineraryPlannerScreen({
    super.key,
    required this.storySlug,
    required this.itinerarySlug,
    this.adopt = false,
  });

  final String storySlug;
  final String itinerarySlug;

  /// Offers "Use for my trip" on a creator's public plan.
  final bool adopt;

  @override
  ConsumerState<ItineraryPlannerScreen> createState() =>
      _ItineraryPlannerScreenState();
}

class _ItineraryPlannerScreenState
    extends ConsumerState<ItineraryPlannerScreen> {
  /// -1 = overview, 0..n-1 = day index
  var _selectedDay = -1;
  var _mode = _PlannerMode.list;

  void _openSpot(BuildContext context, Spot? spot) {
    if (spot == null) return;
    showSpotSheet(context, spot);
  }

  List<RouteMapPoint> _mapPoints(Story story, ItineraryDetail plan) {
    final seen = <String>{};
    final points = <RouteMapPoint>[];
    final days = _selectedDay < 0
        ? plan.days
        : [
            if (_selectedDay >= 0 && _selectedDay < plan.days.length)
              plan.days[_selectedDay],
          ];

    for (final day in days) {
      for (final block in day.blocks) {
        if (block is! SpotBlock) continue;
        final spot = _spotById(story, block.spotId);
        if (spot == null || !spot.hasCoords) continue;
        if (_selectedDay < 0) {
          if (seen.contains(spot.id)) continue;
          seen.add(spot.id);
        }
        points.add(
          RouteMapPoint(
            id: spot.id,
            lat: spot.lat,
            lng: spot.lng,
            label: spot.title,
            type: spot.type,
          ),
        );
      }
    }
    return points;
  }

  Spot? _spotById(Story story, String id) {
    for (final spot in story.spots) {
      if (spot.id == id) return spot;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(
      itineraryPlannerProvider((
        story: widget.storySlug,
        plan: widget.itinerarySlug,
      )),
    );

    return Scaffold(
      backgroundColor: ThColors.background,
      body: async.when(
        loading: () => const ThLoading(),
        error: (e, _) => Center(child: Text(apiErrorMessage(e))),
        data: (bundle) {
          if (bundle == null) {
            return const Center(child: Text('Itinerary not found'));
          }
          final story = bundle.story;
          final plan = bundle.itinerary;
          if (plan.locked) {
            return SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(
                      onPressed: () =>
                          context.canPop() ? context.pop() : context.go('/'),
                    ),
                  ),
                  Expanded(
                    child: LockedGate(
                      title: plan.title,
                      noun: 'plan',
                      priceInr: plan.priceInr ?? 99,
                      onUnlock: () async {
                        final done = await showPurchaseSheet(
                          context,
                          ref,
                          storySlug: story.slug,
                          kind: 'itinerary',
                          itemId: plan.slug,
                          title: plan.title,
                          priceInr: plan.priceInr ?? 99,
                        );
                        if (done && context.mounted) {
                          ref.invalidate(
                            itineraryPlannerProvider((
                              story: widget.storySlug,
                              plan: widget.itinerarySlug,
                            )),
                          );
                          final use = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: const Text('Use this plan?'),
                              content: const Text('Start a trip with these days. You can change the dates.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Not now')),
                                FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Use it')),
                              ],
                            ),
                          );
                          if (use == true && context.mounted) {
                            context.push('/plans/new?story=${story.slug}&itinerary=${plan.slug}');
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
            );
          }
          final dayIndex = _selectedDay;
          final activeDay = dayIndex >= 0 && dayIndex < plan.days.length
              ? plan.days[dayIndex]
              : null;
          final mapPoints = _mapPoints(story, plan);

          return Stack(
            children: [
              Column(
                children: [
                  Expanded(
                    child: _mode == _PlannerMode.list
                        ? CustomScrollView(
                            physics: const BouncingScrollPhysics(),
                            slivers: [
                              _HeroHeader(story: story, plan: plan),
                              SliverPersistentHeader(
                                pinned: true,
                                delegate: _DayChipHeader(
                                  dayCount: plan.days.length,
                                  stopCounts: [
                                    for (final d in plan.days) d.stopCount,
                                  ],
                                  selected: _selectedDay,
                                  mode: _mode,
                                  onSelectDay: (i) {
                                    HapticFeedback.selectionClick();
                                    setState(() => _selectedDay = i);
                                  },
                                  onSelectMode: (mode) {
                                    HapticFeedback.selectionClick();
                                    setState(() => _mode = mode);
                                  },
                                ),
                              ),
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  8,
                                  20,
                                  120,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 320),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    transitionBuilder: (child, anim) {
                                      return FadeTransition(
                                        opacity: anim,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0.04, 0),
                                            end: Offset.zero,
                                          ).animate(anim),
                                          child: child,
                                        ),
                                      );
                                    },
                                    child: activeDay == null
                                        ? _OverviewPane(
                                            key: const ValueKey('overview'),
                                            plan: plan,
                                            story: story,
                                            onOpenDay: (i) => setState(
                                              () => _selectedDay = i,
                                            ),
                                          )
                                        : _DayTimeline(
                                            key: ValueKey('day-$dayIndex'),
                                            dayIndex: dayIndex,
                                            day: activeDay,
                                            plan: plan,
                                            story: story,
                                            onOpenSpot: (spot) =>
                                                _openSpot(context, spot),
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              _MapTopBar(title: plan.title),
                              SizedBox(
                                height: 124,
                                child: Material(
                                  color: ThColors.background.withValues(
                                    alpha: 0.96,
                                  ),
                                  child: _DayChipHeader(
                                    dayCount: plan.days.length,
                                    stopCounts: [
                                      for (final d in plan.days) d.stopCount,
                                    ],
                                    selected: _selectedDay,
                                    mode: _mode,
                                    onSelectDay: (i) {
                                      HapticFeedback.selectionClick();
                                      setState(() => _selectedDay = i);
                                    },
                                    onSelectMode: (mode) {
                                      HapticFeedback.selectionClick();
                                      setState(() => _mode = mode);
                                    },
                                  ).build(context, 0, false),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 96),
                                  child: RouteMap(
                                    key: ValueKey(
                                      'map-$dayIndex-${mapPoints.map((p) => p.id).join('-')}',
                                    ),
                                    points: mapPoints,
                                    connected: mapPoints.length > 1,
                                    // Room for the adopt button laid over the map.
                                    padding: EdgeInsets.only(bottom: widget.adopt ? 64 : 0),
                                    onSelect: (id) => _openSpot(
                                      context,
                                      _spotById(story, id),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
              if (widget.adopt)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 96,
                  child: SafeArea(
                    top: false,
                    child: FilledButton(
                      onPressed: () => context.push(
                        '/plans/new?story=${story.slug}&itinerary=${plan.slug}',
                      ),
                      child: const Text('Use for my trip'),
                    ),
                  ),
                ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: SafeArea(
                  top: false,
                  child: _GlassSummaryBar(plan: plan, story: story),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

enum _PlannerMode { list, map }

class _MapTopBar extends StatelessWidget {
  const _MapTopBar({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ThColors.foreground,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.story, required this.plan});

  final Story story;
  final ItineraryDetail plan;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 260,
      pinned: true,
      stretch: true,
      backgroundColor: ThColors.foreground,
      foregroundColor: Colors.white,
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground, StretchMode.fadeTitle],
        titlePadding: const EdgeInsetsDirectional.only(
          start: 56,
          bottom: 16,
          end: 16,
        ),
        title: Text(
          plan.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: mediaUrl(
                plan.coverUrl.isEmpty ? story.coverUrl : plan.coverUrl,
              ),
              fit: BoxFit.cover,
              errorWidget: (_, _, _) =>
                  Container(color: const Color(0xFF3A555C)),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x5512232A), Color(0xEE12232A)],
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 56,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      '${plan.days.length} days · ${plan.totalStops} stops · ${story.destination.name}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    plan.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayChipHeader extends SliverPersistentHeaderDelegate {
  _DayChipHeader({
    required this.dayCount,
    required this.stopCounts,
    required this.selected,
    required this.mode,
    required this.onSelectDay,
    required this.onSelectMode,
  });

  final int dayCount;
  final List<int> stopCounts;
  final int selected;
  final _PlannerMode mode;
  final ValueChanged<int> onSelectDay;
  final ValueChanged<_PlannerMode> onSelectMode;

  @override
  double get minExtent => 124;

  @override
  double get maxExtent => 124;

  @override
  Widget build(context, shrinkOffset, overlapsContent) {
    final total = stopCounts.fold<int>(0, (n, c) => n + c);
    return Container(
      color: ThColors.background.withValues(alpha: 0.96),
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ModeToggle(mode: mode, onSelect: onSelectMode),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: dayCount + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final isOverview = index == 0;
                final dayIndex = index - 1;
                final isSelected = isOverview
                    ? selected < 0
                    : selected == dayIndex;
                return _DayChip(
                  label: isOverview ? 'All days' : 'Day ${dayIndex + 1}',
                  sub: isOverview
                      ? '$dayCount ${dayCount == 1 ? 'day' : 'days'} \u00b7 $total stops'
                      : '${stopCounts[dayIndex]} ${stopCounts[dayIndex] == 1 ? 'stop' : 'stops'}',
                  selected: isSelected,
                  onTap: () => onSelectDay(isOverview ? -1 : dayIndex),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _DayChipHeader oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.dayCount != dayCount ||
      oldDelegate.stopCounts != stopCounts ||
      oldDelegate.mode != mode;
}

/// Segmented switch (Timeline | Map) with a sliding pill.
class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onSelect});

  final _PlannerMode mode;
  final ValueChanged<_PlannerMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final map = mode == _PlannerMode.map;
    Widget label(String text, IconData icon, bool active, _PlannerMode value) =>
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(value),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: active ? ThColors.foreground : ThColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    text,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: active ? ThColors.foreground : ThColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ThColors.foreground.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: map ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: ThColors.card,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: ThShadows.soft,
                ),
              ),
            ),
          ),
          Row(
            children: [
              label(
                'Timeline',
                Icons.view_agenda_outlined,
                !map,
                _PlannerMode.list,
              ),
              label('Map', Icons.map_outlined, map, _PlannerMode.map),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.sub,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? ThColors.foreground : ThColors.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: selected ? ThShadows.soft : const [],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : ThColors.foreground,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            Text(
              sub,
              style: TextStyle(
                color: selected ? Colors.white70 : ThColors.muted,
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewPane extends StatelessWidget {
  const _OverviewPane({
    super.key,
    required this.plan,
    required this.story,
    required this.onOpenDay,
  });

  final ItineraryDetail plan;
  final Story story;
  final ValueChanged<int> onOpenDay;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.reservations.isNotEmpty) ...[
          const Text(
            'Bookings',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          const SizedBox(height: 10),
          ...plan.reservations.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ReservationCard(reservation: r),
            ),
          ),
          const SizedBox(height: 12),
        ],
        const Text(
          'Days',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        const SizedBox(height: 10),
        ...List.generate(plan.days.length, (i) {
          final day = plan.days[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              onTap: () => onOpenDay(i),
              borderRadius: BorderRadius.circular(20),
              child: Ink(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    colors: [
                      ThColors.card,
                      Color.lerp(ThColors.card, const Color(0xFFD7EBEE), 0.55)!,
                    ],
                  ),
                  border: Border.all(
                    color: ThColors.border.withValues(alpha: 0.8),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: ThColors.foreground,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            day.title.isEmpty ? 'Day ${i + 1}' : day.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          if (day.brief.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              day.brief,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: ThColors.muted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            '${day.stopCount} ${day.stopCount == 1 ? 'stop' : 'stops'} · ${day.blocks.length} ${day.blocks.length == 1 ? 'item' : 'items'}',
                            style: const TextStyle(
                              color: ThColors.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 16,
                      color: ThColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _DayTimeline extends StatelessWidget {
  const _DayTimeline({
    super.key,
    required this.dayIndex,
    required this.day,
    required this.plan,
    required this.story,
    required this.onOpenSpot,
  });

  final int dayIndex;
  final PlanDay day;
  final ItineraryDetail plan;
  final Story story;
  final ValueChanged<Spot?> onOpenSpot;

  Spot? _spot(String id) {
    for (final s in story.spots) {
      if (s.id == id) return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final reservations = plan.reservationsForDay(dayIndex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          day.title.isEmpty ? 'Day ${dayIndex + 1}' : day.title,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 24,
            letterSpacing: -0.4,
          ),
        ),
        if (day.brief.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            day.brief,
            style: const TextStyle(color: ThColors.muted, height: 1.45),
          ),
        ],
        if (reservations.isNotEmpty) ...[
          const SizedBox(height: 14),
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: reservations.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) =>
                  _ReservationPill(reservation: reservations[i]),
            ),
          ),
        ],
        const SizedBox(height: 18),
        if (day.blocks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: ThColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ThColors.border),
            ),
            child: const Text(
              'No stops on this day yet.',
              style: TextStyle(color: ThColors.muted),
            ),
          )
        else
          ..._buildTimelineItems(),
      ],
    );
  }

  List<Widget> _buildTimelineItems() {
    final widgets = <Widget>[];
    for (var i = 0; i < day.blocks.length; i++) {
      final block = day.blocks[i];
      if (block is SpotBlock && block.commute != null && i > 0) {
        widgets.add(_CommuteBridge(commute: block.commute!));
      }
      if (block is SpotBlock) {
        final spot = _spot(block.spotId);
        widgets.add(
          _SpotNode(
            index: i + 1,
            block: block,
            spot: spot,
            isLast: i == day.blocks.length - 1,
            onTap: () => onOpenSpot(spot),
          ),
        );
      } else if (block is NoteBlock) {
        widgets.add(
          _NoteNode(body: block.body, isLast: i == day.blocks.length - 1),
        );
      }
    }
    return widgets;
  }
}

class _CommuteBridge extends StatelessWidget {
  const _CommuteBridge({required this.commute});

  final CommuteLeg commute;

  IconData get _icon => switch (commute.mode) {
    'cycle' => Icons.pedal_bike_rounded,
    'cab' => Icons.local_taxi_rounded,
    'public' => Icons.directions_bus_rounded,
    'self_drive' => Icons.directions_car_rounded,
    'flight' => Icons.flight_rounded,
    _ => Icons.directions_walk_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final minutes = commute.minutes;
    return Padding(
      padding: const EdgeInsets.only(left: 18, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 2,
            height: 28,
            margin: const EdgeInsets.only(right: 18),
            decoration: BoxDecoration(
              color: ThColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: ThColors.foreground.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: ThColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_icon, size: 15, color: ThColors.muted),
                const SizedBox(width: 6),
                Text(
                  [
                    commute.label,
                    if (minutes != null) '${minutes}m',
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ThColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotNode extends StatelessWidget {
  const _SpotNode({
    required this.index,
    required this.block,
    required this.spot,
    required this.isLast,
    required this.onTap,
  });

  final int index;
  final SpotBlock block;
  final Spot? spot;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = spot?.images.isNotEmpty == true ? spot!.images.first : '';
    final title = spot?.title.isNotEmpty == true ? spot!.title : block.body;
    final type = spot?.type ?? 'spot';

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 36,
              child: Column(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ThColors.primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: ThColors.primary.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      '$index',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: ThColors.border,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Material(
                color: ThColors.card,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: ThColors.border.withValues(alpha: 0.75),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: ThColors.foreground.withValues(alpha: 0.04),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 64,
                            height: 64,
                            child: image.isEmpty
                                ? Container(
                                    color: ThColors.border,
                                    child: const Icon(
                                      Icons.place_outlined,
                                      color: ThColors.muted,
                                    ),
                                  )
                                : CachedNetworkImage(
                                    imageUrl: mediaUrl(image),
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) =>
                                        Container(color: ThColors.border),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                type.toUpperCase(),
                                style: const TextStyle(
                                  color: ThColors.primary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  if (spot != null && spot!.avgMinutes > 0) ...[
                                    const SizedBox(width: 8),
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        _duration(spot!.avgMinutes),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: ThColors.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (spot?.address.isNotEmpty == true) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.place_outlined,
                                      size: 14,
                                      color: ThColors.muted,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        spot!.address,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: ThColors.muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (spot != null && spot!.avgCostThb > 0) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFCFEBE3),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    formatInr(spot!.avgCostThb),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: Color(0xFF1F5A4B),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}

class _NoteNode extends StatelessWidget {
  const _NoteNode({required this.body, required this.isLast});

  final String body;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 36,
              child: Column(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: ThColors.card,
                      shape: BoxShape.circle,
                      border: Border.all(color: ThColors.border, width: 2),
                    ),
                    child: const Icon(
                      Icons.notes_rounded,
                      size: 14,
                      color: ThColors.muted,
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: ThColors.border,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FAF9),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: ThColors.border.withValues(alpha: 0.7),
                  ),
                ),
                child: Text(body, style: const TextStyle(height: 1.45)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReservationCard extends StatelessWidget {
  const _ReservationCard({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: ThColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              switch (reservation.type) {
                'stay' || 'hotel' => Icons.hotel_rounded,
                'rental' || 'car' => Icons.directions_car_rounded,
                'flight' => Icons.flight_rounded,
                _ => Icons.confirmation_number_rounded,
              },
              color: ThColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reservation.typeLabel,
                  style: const TextStyle(color: ThColors.muted, fontSize: 12),
                ),
                Text(
                  reservation.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          Text(
            reservation.fromDay == reservation.toDay
                ? 'Day ${reservation.fromDay + 1}'
                : 'D${reservation.fromDay + 1}–${reservation.toDay + 1}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ReservationPill extends StatelessWidget {
  const _ReservationPill({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ThColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '${reservation.typeLabel}: ${reservation.title}',
        style: const TextStyle(
          color: ThColors.primary,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _GlassSummaryBar extends StatelessWidget {
  const _GlassSummaryBar({required this.plan, required this.story});

  final ItineraryDetail plan;
  final Story story;

  @override
  Widget build(BuildContext context) {
    var budget = 0;
    for (final day in plan.days) {
      for (final block in day.blocks) {
        if (block is SpotBlock) {
          for (final s in story.spots) {
            if (s.id == block.spotId) budget += s.avgCostThb;
          }
          budget += block.commute?.costThb ?? 0;
        }
      }
    }
    for (final r in plan.reservations) {
      budget += r.estCostThb ?? 0;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: ThColors.card.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: ThColors.border),
        boxShadow: [
          BoxShadow(
            color: ThColors.foreground.withValues(alpha: 0.1),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          _stat('${plan.days.length}', 'Days'),
          _divider(),
          _stat('${plan.totalStops}', 'Stops'),
          _divider(),
          _stat(budget > 0 ? formatInrCompact(budget) : '—', 'Est.'),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          Text(
            label,
            style: const TextStyle(color: ThColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 28, color: ThColors.border);
}
