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

/// What the map shows for one [day], or for the whole trip when it is 0.
/// Items with a Google place come in visit order, numbered as in the day's
/// list, or by day for the whole trip. A place without a pinned item is there
/// itself, so there is always a real map to look at.
List<RouteMapPoint> planPoints(PlanView plan, int day) {
  final whole = day == 0;
  final days = whole ? plan.days : [plan.days[day - 1]];
  bool pinned(PlanDay d) => d.items.any((i) => i.place?.hasPoint ?? false);
  final points = <RouteMapPoint>[];
  for (final d in days) {
    var n = 0;
    for (final i in d.items) {
      if (!(i.place?.hasPoint ?? false)) continue;
      n++;
      points.add(
        RouteMapPoint(
          id: i.id,
          lat: i.place!.lat!,
          lng: i.place!.lng!,
          label: i.title,
          number: whole ? d.n : n,
        ),
      );
    }
  }
  final areas = <String, RouteMapPoint>{};
  for (final d in days) {
    final empty = whole
        ? !plan.days.any((o) => o.place == d.place && pinned(o))
        : !pinned(d);
    final stop = plan.stops
        .where((s) => s.place == d.place && s.lat != null && s.lng != null)
        .firstOrNull;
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

/// The map on the whole screen, with a chip for every day.
Future<void> openPlanMap(
  BuildContext context,
  String planId, {
  required int day,
  required ValueChanged<String> onSelect,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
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

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    if (plan == null) return const Scaffold(backgroundColor: Hue.ground);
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
                  : RouteMap(
                      key: ValueKey(day),
                      points: points,
                      connected: day > 0 && points.length > 1,
                      areaZoom:
                          plan.stops.length == 1 &&
                              plan.stops.first.place == plan.summary.destination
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
            ),
          ],
        ),
      ),
    );
  }
}

/// The day or the whole trip on Google Maps. Without pinned items it opens on
/// the place itself, so there is always a real map to look at.
class PlanMapCard extends StatelessWidget {
  const PlanMapCard({
    super.key,
    required this.plan,
    required this.day,
    required this.whole,
    this.onToggle,
    required this.onSelect,
    required this.onDay,
    required this.onExpand,
  });
  final VoidCallback onExpand;
  final PlanView plan;
  final PlanDay day;
  final bool whole;

  /// Null: only one view, so no switch.
  final ValueChanged<bool>? onToggle;
  final ValueChanged<String> onSelect;

  /// Opens a day, from the pin of a place on the whole-trip map.
  final ValueChanged<int> onDay;

  @override
  Widget build(BuildContext context) {
    final points = planPoints(plan, whole ? 0 : day.n);
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 190,
        child: Stack(
          children: [
            Positioned.fill(
              child: points.isNotEmpty
                  ? RouteMap(
                      points: points,
                      onSelect: (id) =>
                          dayOfPin(id) > 0 ? onDay(dayOfPin(id)) : onSelect(id),
                      connected: !whole && points.length > 1,
                      // A plan for a whole country has no town to open on.
                      areaZoom: day.place == plan.summary.destination ? 6 : 11,
                      padding: EdgeInsets.only(top: onToggle == null ? 0 : 48),
                      fitMargin: 22,
                    )
                  : const MapMessage(
                      'Add a place from search and it shows here on the map.',
                    ),
            ),
            if (onToggle != null)
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Hue.white,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: Hue.cardShadow,
                  ),
                  child: Row(
                    children: [
                      for (final opt in const ['This day', 'Whole trip'])
                        GestureDetector(
                          onTap: () => onToggle!(opt == 'Whole trip'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: (opt == 'Whole trip') == whole
                                  ? Hue.ink
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              opt,
                              style: Hue.body(
                                12,
                                weight: FontWeight.w700,
                                color: (opt == 'Whole trip') == whole
                                    ? Colors.white
                                    : Hue.ink,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Positioned(
              right: 8,
              top: 6,
              child: IconButton.filled(
                tooltip: 'Open the full map',
                onPressed: onExpand,
                style: IconButton.styleFrom(backgroundColor: Hue.white),
                icon: const Icon(
                  Icons.open_in_full_rounded,
                  size: 18,
                  color: Hue.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
