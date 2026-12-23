import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import 'new_trip_screen.dart' show areasProvider;
import 'plan_sheets.dart' show showRouteSheet;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'share_trip_sheet.dart';

/// What can be changed about a whole trip, from any page that shows it.

Future<void> _save(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() call,
  String done,
) async {
  try {
    await call();
    ref.invalidate(dayOffersProvider);
    if (context.mounted) hueToast(context, done);
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}

/// Places in order, with the nights in each.
Future<void> editRoute(
  BuildContext context,
  WidgetRef ref,
  String planId,
  PlanView plan,
) async {
  List<TripArea> known;
  try {
    known = await ref.read(areasProvider(plan.summary.destination).future);
  } catch (_) {
    // Typing a place still works.
    known = const [];
  }
  if (!context.mounted) return;
  final stops = await showRouteSheet(context, plan, known);
  if (stops == null || !context.mounted) return;
  await _save(
    context,
    ref,
    () => ref.read(planProvider(planId).notifier).setRoute(stops),
    'Places saved',
  );
}

/// The date of day 1; the rest follows.
Future<void> editDates(
  BuildContext context,
  WidgetRef ref,
  String planId,
  PlanView plan,
) async {
  final now = DateTime.now();
  final start = await showHueDate(
    context,
    title: 'Which date is Day 1?',
    sub: 'The rest of your ${plan.days.length} days follow from it.',
    first: DateTime(now.year, now.month, now.day),
    last: DateTime(now.year + 2, now.month, now.day),
    value: DateTime.tryParse(plan.days.firstOrNull?.date ?? ''),
    span: plan.days.length,
  );
  if (start == null || !context.mounted) return;
  await _save(
    context,
    ref,
    () => ref.read(planProvider(planId).notifier).setDates(start),
    'Dates set',
  );
}

/// Dates, places and people side by side; a tap changes one.
class TripSettings extends ConsumerWidget {
  const TripSettings({super.key, required this.planId, required this.plan});
  final String planId;
  final PlanView plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = plan.summary;
    final people = s.share.people.length;
    final stops = plan.stops.length;
    Widget tile(
      IconData icon,
      String label,
      String value,
      VoidCallback onTap,
    ) => Expanded(
      child: Semantics(
        button: true,
        child: HueCard(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: Hue.link),
              const SizedBox(height: 8),
              Text(label, style: Hue.body(12, color: Hue.muted)),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(14, weight: FontWeight.w700, height: 1.3),
              ),
            ],
          ),
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tile(
            Icons.calendar_month_outlined,
            'Dates',
            s.flexible ? 'Set dates' : plan.days.first.label,
            () => editDates(context, ref, planId, plan),
          ),
          const SizedBox(width: 8),
          tile(
            Icons.route_outlined,
            'Places',
            '$stops ${stops == 1 ? 'place' : 'places'}',
            () => editRoute(context, ref, planId, plan),
          ),
          const SizedBox(width: 8),
          tile(
            Icons.group_outlined,
            'People',
            people > 1 ? '$people going' : 'Invite',
            () => showShareTrip(context, planId),
          ),
        ],
      ),
    );
  }
}
