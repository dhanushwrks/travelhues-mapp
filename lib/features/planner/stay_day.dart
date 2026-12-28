import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../reels/wishlist.dart';
import 'between_items.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// What to save for the ride back to the stay. Its words follow the stay.
Map<String, dynamic> backBody(int day, String stay) => {
  'day': day,
  'kind': 'Commute',
  'title': 'Back to $stay',
  'source': 'search',
  'details': {'back': true},
};

/// "Walk, 900 m, about 12 min". Empty: one of the two is not on the map.
String wayWords(DayEnd? end) => end == null || end.options.isEmpty
    ? ''
    : '${end.options.first.mode}, ${end.options.first.sub.replaceFirst(' without traffic', '')}';

/// The stay in a day: leaving it, checking out of it, or going back to it.
class StayRow extends StatelessWidget {
  const StayRow({
    super.key,
    required this.icon,
    required this.title,
    this.sub = '',
    this.action = '',
    this.done = false,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String sub;

  /// The words at the end, such as "Add" or a time.
  final String action;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Hue.sand,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: Hue.ink2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(14, weight: FontWeight.w600, height: 1.3),
                ),
                if (sub.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(12, color: Hue.muted, height: 1.4),
                    ),
                  ),
              ],
            ),
          ),
          if (action.isNotEmpty) ...[
            const SizedBox(width: 10),
            Text(
              action,
              style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
            ),
          ],
          if (done) ...[
            const SizedBox(width: 10),
            Icon(
              Icons.check_circle_rounded,
              size: 20,
              color: Hue.green,
              semanticLabel: 'On your day',
            ),
          ],
        ],
      ),
    ),
  );
}

/// How a day starts: the stay they wake up in, or check out of, or the airport
/// after a night in the air, and the way to the first place.
List<Widget> dayStart(
  PlanDay d, {
  required ValueChanged<String> onStay,
  required VoidCallback onWay,

  /// Null: only looking.
  VoidCallback? onCheckOut,
}) {
  final start = d.start;
  final out = d.checkOut != null && d.checkOutAt == 0;
  return [
    if (out)
      checkOutRow(d, onStay: onStay, onCheckOut: onCheckOut)
    else if (d.startsAtAirport)
      StayRow(
        icon: Icons.flight_land_rounded,
        title: start!.title,
        onTap: () => onStay(start.itemId),
      )
    else if (start != null)
      StayRow(
        icon: Icons.hotel_rounded,
        title: 'Start from ${start.title}',
        onTap: () => onStay(start.itemId),
      ),
    if (start != null && start.options.isNotEmpty)
      BetweenItems(
        after: start.title,
        hop: Hop(from: start.itemId, to: start.placeId, options: start.options),
        onWay: onWay,
      ),
  ];
}

Widget checkOutRow(
  PlanDay d, {
  required ValueChanged<String> onStay,
  VoidCallback? onCheckOut,
}) {
  final out = d.checkOut!;
  return StayRow(
    icon: Icons.luggage_rounded,
    title: 'Check out of ${out.title}',
    sub: out.time.isEmpty ? '' : 'By ${out.time}',
    action: onCheckOut == null
        ? ''
        : out.time.isEmpty
        ? 'Set time'
        : 'Change',
    onTap: onCheckOut ?? () => onStay(out.itemId),
  );
}

/// Asks when they check in or out, and saves it with the stay.
Future<void> askStayTime(
  BuildContext context,
  WidgetRef ref,
  String planId, {
  required String itemId,
  required String time,
  required bool out,
}) async {
  final picked = await showHueTime(
    context,
    title: out ? 'Check-out time' : 'Check-in time',
    value: time,
  );
  if (picked == null || picked == time || !context.mounted) return;
  try {
    await ref
        .read(planProvider(planId).notifier)
        .patchItem(
          itemId,
          out
              ? {
                  'details': {'checkOut': picked},
                }
              : {'time': picked},
        );
  } catch (e) {
    if (context.mounted) {
      sayFailed(
        context,
        hueError(e),
        inSheet: ModalRoute.of(context) is PopupRoute,
      );
    }
  }
}
