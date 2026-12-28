import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/widgets/map_support.dart';
import '../../shared/widgets/route_map.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

const _dayPin = 'day-';

/// The day behind the pin of a whole place, or 0 for a pinned item.
int dayOfPin(String id) =>
    id.startsWith(_dayPin) ? int.parse(id.substring(_dayPin.length)) : 0;

const _notByRoad = {'Train', 'Ferry', 'Flight'};

/// What the map shows for one [day], or for the whole trip when it is 0.
///
/// The whole trip is its places, named and numbered by the day you get there.
/// A day is its items with a Google place, numbered as in the day's list. A
/// place without a pinned item is there itself, so there is always a real map
/// to look at.
List<RouteMapPoint> planPoints(PlanView plan, int day) {
  final whole = day == 0;
  if (whole) {
    final places = _placePoints(plan);
    if (places.length > 1) return places;
  }
  final days = whole ? plan.days : [plan.days[day - 1]];
  bool pinned(PlanDay d) => d.items.any((i) => i.place?.hasPoint ?? false);
  final points = <RouteMapPoint>[];
  for (final d in days) {
    final hops = {for (final h in d.hops) h.to: h.options.first};
    var n = 0;
    var byRoad = true;
    for (final i in d.items) {
      if (_notByRoad.contains(i.kind)) byRoad = false;
      if (i.back && !whole) {
        // Back at the stay: the way on starts there, not at the place before.
        final stay = _stayNamed(plan, d, i.title.replaceFirst('Back to ', ''));
        if (stay == null) continue;
        points.add(
          RouteMapPoint(
            id: i.id,
            lat: stay.lat!,
            lng: stay.lng!,
            label: i.title,
            byRoad: byRoad && !i.sub.startsWith('Walk'),
            // Without a pin of its own that day it gets a dot, once.
            dot: Hue.green,
            again: points.any((p) => p.lat == stay.lat && p.lng == stay.lng),
          ),
        );
        byRoad = true;
        continue;
      }
      if (!(i.place?.hasPoint ?? false)) continue;
      n++;
      final way = hops[i.id];
      points.add(
        RouteMapPoint(
          id: i.id,
          lat: i.place!.lat!,
          lng: i.place!.lng!,
          label: i.title,
          number: whole ? d.n : n,
          byRoad:
              byRoad &&
              way?.mode.toLowerCase() != 'walk' &&
              !_notByRoad.contains(way?.kind),
        ),
      );
      byRoad = true;
    }
  }
  final areas = <String, RouteMapPoint>{};
  for (final d in days) {
    final empty = whole
        ? !plan.days.any((o) => o.place == d.place && pinned(o))
        : !pinned(d);
    final stop = _stopOf(plan, d.place);
    if (!empty || stop == null) continue;
    areas.putIfAbsent(
      d.place,
      () => RouteMapPoint(
        id: '$_dayPin${d.n}',
        lat: stop.lat!,
        lng: stop.lng!,
        label: d.place,
        number: whole ? d.n : null,
        area: true,
      ),
    );
  }
  return [...points, ...areas.values];
}

/// Where the stay called [name] is, when it was found on Google. The latest one
/// before the end of day [d].
PlacePin? _stayNamed(PlanView plan, PlanDay d, String name) => [
  for (final o in plan.days)
    if (o.n <= d.n)
      for (final i in o.items)
        if (i.kind == 'Stay' && i.title == name && (i.place?.hasPoint ?? false))
          i.place!,
].lastOrNull;

PlanStop? _stopOf(PlanView plan, String place) => plan.stops
    .where((s) => s.place == place && s.lat != null && s.lng != null)
    .firstOrNull;

/// The places of the trip in the order you get to them.
List<RouteMapPoint> _placePoints(PlanView plan) {
  final points = <RouteMapPoint>[];
  void add(PlanDay d, String place) {
    if (points.lastOrNull?.label == place) return;
    final stop = _stopOf(plan, place);
    if (stop == null) return;
    points.add(
      RouteMapPoint(
        id: '$_dayPin${d.n}',
        lat: stop.lat!,
        lng: stop.lng!,
        label: place,
        number: d.n,
        area: true,
        // Back in a place that has its name on the map already.
        named: !points.any((p) => p.label == place),
        byRoad: !d.items.any((x) => _notByRoad.contains(x.kind)),
      ),
    );
  }

  for (final d in plan.days) {
    if (d.home) continue;
    add(d, d.place);
    for (final t in d.trips) {
      add(d, t.place);
    }
  }
  return points;
}

/// The map on the whole screen, with a chip for every day.
Future<void> openPlanMap(
  BuildContext context,
  String planId, {
  required int day,
  required ValueChanged<String> onSelect,

  /// Where the small map is on screen: the large one grows out of it.
  Rect? from,
}) => Navigator.of(context, rootNavigator: true).push(
  HueGrowRoute<void>(
    from: from,
    builder: (_) =>
        _PlanMapScreen(planId: planId, day: day, onSelect: onSelect),
  ),
);

class _PlanMapScreen extends ConsumerStatefulWidget {
  const _PlanMapScreen({
    required this.planId,
    required this.day,
    required this.onSelect,
  });
  final String planId;
  final int day;
  final ValueChanged<String> onSelect;

  @override
  ConsumerState<_PlanMapScreen> createState() => _PlanMapScreenState();
}

class _PlanMapScreenState extends ConsumerState<_PlanMapScreen> {
  late int day = widget.day;
  final _pilot = MapPilot();

  @override
  void dispose() {
    _pilot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    if (plan == null) return Scaffold(backgroundColor: Hue.ground);
    if (day > plan.days.length) day = 0;
    final points = planPoints(plan, day);
    return Scaffold(
      backgroundColor: Hue.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 0, 10),
              child: Row(
                children: [
                  HueRoundButton(
                    icon: Icons.close_rounded,
                    label: 'Close the map',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final n in [
                            0,
                            for (final d in plan.days) d.n,
                          ]) ...[
                            HueChip(
                              n == 0 ? 'Whole trip' : 'Day $n',
                              selected: day == n,
                              onTap: () => setState(() => day = n),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: points.isEmpty
                  ? const MapMessage(
                      'Add a place from search and it shows here on the map.',
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        RouteMap(
                          points: points,
                          globe: 'trip ${widget.planId}',
                          pilot: _pilot,
                          padding: EdgeInsets.only(
                            bottom: 72 + MediaQuery.paddingOf(context).bottom,
                          ),
                          connected: joined(points),
                          areaZoom:
                              plan.stops.length == 1 &&
                                  plan.stops.first.place ==
                                      plan.summary.destination
                              ? 6
                              : 12,
                          onSelect: (id) {
                            if (dayOfPin(id) > 0) {
                              setState(() => day = dayOfPin(id));
                              return;
                            }
                            Navigator.of(context).pop();
                            widget.onSelect(id);
                          },
                        ),
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 14 + MediaQuery.paddingOf(context).bottom,
                          child: _MapControls(
                            pilot: _pilot,
                            canTour: points.length > 1,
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

/// Under the full map: the tour and the globe, or where the tour is now.
class _MapControls extends StatelessWidget {
  const _MapControls({required this.pilot, required this.canTour});
  final MapPilot pilot;
  final bool canTour;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pilot,
    builder: (context, _) {
      final at = pilot.at;
      return AnimatedSwitcher(
        duration: HueMotion.of(context, HueMotion.soft),
        switchInCurve: HueMotion.curve,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: animation.drive(
              Tween(begin: const Offset(0, 0.25), end: Offset.zero),
            ),
            child: child,
          ),
        ),
        child: at != null
            ? HueCard(
                key: ValueKey(at.id),
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        at.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(16, weight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: pilot.stop,
                      child: Text(
                        'Stop',
                        style: Hue.body(
                          14,
                          weight: FontWeight.w700,
                          color: Hue.link,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Row(
                key: const ValueKey('controls'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (canTour) ...[
                    HueButton(
                      'Fly through',
                      icon: Icons.flight_takeoff_rounded,
                      expand: false,
                      onPressed: pilot.tour,
                    ),
                    const SizedBox(width: 10),
                  ],
                  HueRoundButton(
                    icon: Icons.public_rounded,
                    label: 'See it on the globe',
                    onTap: pilot.globe,
                  ),
                ],
              ),
      );
    },
  );
}

/// Whether a line joins them: the stops of a day, or the places of the trip.
bool joined(List<RouteMapPoint> points) {
  if (points.length < 2) return false;
  final pins = points.where((p) => p.dot == null);
  return points.every((p) => p.named) ||
      pins.map((p) => p.number).toSet().length == pins.length;
}

/// A day, or the whole trip when [day] is 0, on Google Maps. It keeps the same
/// map while the day changes, so the camera glides from one day to the next.
class PlanMapCard extends StatelessWidget {
  const PlanMapCard({
    super.key,
    required this.plan,
    required this.day,
    required this.onSelect,
    required this.onDay,
    required this.onExpand,
    this.active = '',
    this.height = 190,
    this.onHide,
  });
  final PlanView plan;
  final int day;

  /// The item picked in the list.
  final String active;
  final double height;
  final ValueChanged<String> onSelect;

  /// Opens a day, from the pin of a place on the whole-trip map.
  final ValueChanged<int> onDay;

  /// With where this card is on screen, for the large map to grow out of.
  final ValueChanged<Rect?> onExpand;

  /// Null: the map cannot be put away.
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) {
    final points = planPoints(plan, day);
    final place = plan.days[day == 0 ? 0 : day - 1].place;
    Widget round(IconData icon, String tip, VoidCallback onTap) => IconButton(
      tooltip: tip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: Hue.white,
        shadowColor: Hue.ink,
        elevation: 1,
      ),
      icon: Icon(icon, size: 18, color: Hue.ink),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: points.isNotEmpty
                  ? RouteMap(
                      points: points,
                      globe: 'trip ${plan.summary.id}',
                      active: active,
                      onSelect: (id) =>
                          dayOfPin(id) > 0 ? onDay(dayOfPin(id)) : onSelect(id),
                      connected: joined(points),
                      // A plan for a whole country has no town to open on.
                      areaZoom: place == plan.summary.destination ? 6 : 11,
                      fitMargin: points.any((p) => p.named) ? 48 : 34,
                    )
                  : const MapMessage(
                      'Add a place from search and it shows here on the map.',
                    ),
            ),
            Positioned(
              right: 6,
              top: 4,
              child: Row(
                children: [
                  if (onHide != null)
                    round(
                      Icons.keyboard_arrow_up_rounded,
                      'Hide the map',
                      onHide!,
                    ),
                  round(
                    Icons.open_in_full_rounded,
                    'Open the full map',
                    () => onExpand(rectOf(context)),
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
