import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/hue/hue_kit.dart';
import 'trip_route.dart';

/// The places of a trip in order: drag one to move it, change its nights, or
/// travel there overnight. No nights makes it a day trip.
class RouteList extends StatelessWidget {
  const RouteList({
    super.key,
    required this.stops,
    required this.onMove,
    required this.onNights,
    required this.onOvernight,
    required this.onRemove,
    this.canAdd = true,
    this.fromHome = false,
    this.keepOne = false,
  });
  final List<RouteStop> stops;
  final void Function(int from, int to) onMove;
  final void Function(int at, int nights) onNights;
  final ValueChanged<int> onOvernight;
  final ValueChanged<int> onRemove;

  /// The trip has room for another night.
  final bool canAdd;

  /// The way from home can be a night journey too.
  final bool fromHome;

  /// The last place cannot be taken out.
  final bool keepOne;

  /// Set on the country of each place, when there is more than one.
  bool get _abroad =>
      {
        for (final s in stops)
          if (s.country.isNotEmpty) s.country,
      }.length >
      1;

  @override
  Widget build(BuildContext context) {
    final beds = stops.where((s) => s.nights > 0).length;
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorder: (from, to) => onMove(from, to > from ? to - 1 : to),
      children: [
        for (final (i, s) in stops.indexed)
          Padding(
            key: ValueKey('${s.id}-${s.place}-$i'),
            padding: const EdgeInsets.only(bottom: 8),
            child: HueCard(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: Semantics(
                          label: 'Move ${s.place}',
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(
                              Icons.drag_handle_rounded,
                              color: Hue.faint,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: s.place,
                            style: Hue.body(15, weight: FontWeight.w700),
                            children: [
                              if (_abroad && s.country != s.place)
                                TextSpan(
                                  text: '  ${s.country}',
                                  style: Hue.body(13, color: Hue.muted),
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove ${s.place}',
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Hue.muted,
                        ),
                        onPressed: keepOne && stops.length < 2
                            ? null
                            : () => onRemove(i),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 6,
                      children: [
                        if (s.nights > 0 && (i > 0 || fromHome))
                          _Overnight(
                            stop: s,
                            fromHome: i == 0,
                            onTap: () => onOvernight(i),
                          )
                        else
                          Text(
                            s.nights == 0
                                ? 'No hotel here'
                                : i == 0
                                ? 'You start here'
                                : '',
                            style: Hue.body(13, color: Hue.muted),
                          ),
                        HueCounter(
                          text: nightsText(s.nights),
                          lessLabel: s.nights == 1
                              ? 'Make ${s.place} a day trip'
                              : 'Fewer nights in ${s.place}',
                          moreLabel: 'More nights in ${s.place}',
                          onLess:
                              s.nights > 1 ||
                                  (s.nights == 1 && beds > 1 && i > 0)
                              ? () => onNights(i, s.nights - 1)
                              : null,
                          onMore: canAdd && s.nights < 30
                              ? () => onNights(i, s.nights + 1)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Travel there through the night, or by day.
class _Overnight extends StatelessWidget {
  const _Overnight({
    required this.stop,
    required this.fromHome,
    required this.onTap,
  });
  final RouteStop stop;
  final bool fromHome;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = stop.overnight;
    return Semantics(
      container: true,
      button: true,
      toggled: on,
      onTap: onTap,
      label: fromHome
          ? 'Travel from home overnight'
          : 'Travel to ${stop.place} overnight',
      excludeSemantics: true,
      child: Material(
        color: on ? Hue.ink : Hue.sand,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  on ? Icons.nights_stay_rounded : Icons.nights_stay_outlined,
                  size: 16,
                  color: on ? Colors.white : Hue.ink2,
                ),
                const SizedBox(width: 6),
                Text(
                  'Overnight',
                  style: Hue.body(
                    13,
                    weight: FontWeight.w600,
                    color: on ? Colors.white : Hue.ink2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
