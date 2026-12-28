import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// A trip while it happens: where we are in it, what is next, and starting it.
/// Everything goes by the phone's clock, which follows the traveller.

/// What time it is. Tests set their own.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// The day [now] is on. The first before the trip, the last after it.
PlanDay? todayOf(PlanView plan, DateTime now) {
  if (plan.days.isEmpty) return null;
  final today = ymd(now);
  return plan.days.where((d) => d.date.compareTo(today) <= 0).lastOrNull ??
      plan.days.first;
}

/// "09:30" as minutes past midnight.
int? minutesOf(String time) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(time);
  return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

/// How long something with a time still counts as going on.
const _stillOn = 90;

/// What to do now: the next thing on [day] that is not ticked or skipped. What
/// a later time has passed is left behind. Null: nothing more today.
PlanItem? nextUp(
  PlanDay day,
  DateTime now, {
  String Function(PlanItem)? visit,
}) {
  final open = [
    for (final i in day.items)
      if (i.kind != 'Note' && (visit?.call(i) ?? i.visit).isEmpty) i,
  ];
  if (day.date != ymd(now)) return open.firstOrNull;
  final at = now.hour * 60 + now.minute;
  final passed = open.lastIndexWhere(
    (i) => (minutesOf(i.time) ?? 1 << 20) <= at,
  );
  if (passed < 0) return open.firstOrNull;
  final on = at - minutesOf(open[passed].time)! <= _stillOn;
  return open.skip(on ? passed : passed + 1).firstOrNull;
}

/// Whether [item] has begun: "Now", not "Next up".
bool isNow(PlanItem item, PlanDay day, DateTime now) {
  final at = minutesOf(item.time);
  return day.date == ymd(now) && at != null && at <= now.hour * 60 + now.minute;
}

/// The latest day before today that nobody closed. Only one is asked about.
PlanDay? forgottenDay(PlanView plan, DateTime now) {
  final last = plan.days
      .where((d) => !d.homeward && d.date.compareTo(ymd(now)) < 0)
      .lastOrNull;
  return last == null || last.closed ? null : last;
}

/// Directions from where the phone is. Null for what is not a place to go to.
String? directionsTo(PlanItem item, PlanDay day) {
  if (item.kind == 'Note' || item.kind == 'Commute') return null;
  if (item.ride != null) return item.ride!.url;
  if (item.leg.isNotEmpty || !(item.isPlace || item.kind == 'Stay')) {
    return null;
  }
  final pin = item.place;
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': pin != null && pin.hasPoint
        ? '${pin.lat},${pin.lng}'
        : [
            item.title,
            day.place,
            day.country,
          ].where((e) => e.isNotEmpty).join(', '),
    if (pin != null && pin.placeId.isNotEmpty)
      'destination_place_id': pin.placeId,
  }).toString();
}

Future<void> openDirections(BuildContext context, String url) async {
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false);
  if (!ok && context.mounted) hueToast(context, 'Maps could not be opened');
}

/// Starts a trip and opens its Today page.
Future<void> startTrip(BuildContext context, WidgetRef ref, String id) async {
  // Kept alive until it is saved, also when no page shows the trip yet.
  final hold = ref.listenManual(planProvider(id), (_, _) {});
  try {
    await ref.read(planProvider(id).future);
    await ref.read(planProvider(id).notifier).start(true);
    HapticFeedback.mediumImpact();
    if (context.mounted) context.push('/trips/plan/$id/today');
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  } finally {
    hold.close();
  }
}

/// Offered from the day before. The trip never starts by itself.
class StartTripCard extends ConsumerStatefulWidget {
  const StartTripCard({super.key, required this.trip});
  final PlanSummary trip;

  @override
  ConsumerState<StartTripCard> createState() => _StartTripCardState();
}

class _StartTripCardState extends ConsumerState<StartTripCard> {
  bool _busy = false;

  Future<void> _start() async {
    setState(() => _busy = true);
    await startTrip(context, ref, widget.trip.id);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    // Kept on the phone from here, so it also starts without a connection.
    ref.watch(planProvider(widget.trip.id));
    final at = widget.trip.dayAt(ref.watch(clockProvider)()) ?? 0;
    return HueCard(
      color: Hue.panel,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            at < 1
                ? '${widget.trip.title} starts tomorrow'
                : at == 1
                ? '${widget.trip.title} starts today'
                : '${widget.trip.title}, day $at',
            style: Hue.display(22, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            'See what is next, tick off places and keep a line about each day.',
            style: Hue.body(14, color: Colors.white),
          ),
          const SizedBox(height: 14),
          HueButton('Start trip', busy: _busy, onPressed: _start),
        ],
      ),
    );
  }
}

/// Home, while a trip is on.
class TripNowCard extends ConsumerWidget {
  const TripNowCard({super.key, required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(planProvider(planId));
    final plan = async.asData?.value;
    if (plan == null) {
      return async.hasError
          ? HueError(
              error: async.error!,
              onRetry: () => ref.invalidate(planProvider(planId)),
            )
          : const HueLoading(height: 220);
    }
    final now = ref.watch(clockProvider)();
    final day = todayOf(plan, now);
    if (day == null) return const SizedBox.shrink();
    final before = day.date.compareTo(ymd(now)) > 0;
    final next = day.closed ? null : nextUp(day, now);
    void open() => context.push('/trips/plan/$planId/today');
    return HueCard(
      color: Hue.panel,
      padding: const EdgeInsets.all(18),
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            before
                ? '${plan.summary.title}, tomorrow'
                : 'Day ${day.n} of ${plan.days.length}, ${day.where}',
            style: Hue.body(14, color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(
            next?.title ??
                (day.closed
                    ? 'Day ${day.n} is closed'
                    : 'Nothing more planned'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Hue.display(24, color: Colors.white),
          ),
          if (next != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  before
                      ? 'First up'
                      : isNow(next, day, now)
                      ? 'Now'
                      : 'Next up',
                  if (next.time.isNotEmpty) next.time,
                ].join(', '),
                style: Hue.body(14, color: Colors.white),
              ),
            ),
          const SizedBox(height: 14),
          HueButton(before ? 'See day 1' : 'Open today', onPressed: open),
        ],
      ),
    );
  }
}

/// One line on top of the plan: start the trip, or go to today.
class TripModeBar extends ConsumerStatefulWidget {
  const TripModeBar({super.key, required this.plan});
  final PlanView plan;

  @override
  ConsumerState<TripModeBar> createState() => _TripModeBarState();
}

class _TripModeBarState extends ConsumerState<TripModeBar> {
  bool _busy = false;

  Future<void> _tap() async {
    final trip = widget.plan.summary;
    if (trip.startedAt.isNotEmpty) {
      await context.push('/trips/plan/${trip.id}/today');
      return;
    }
    setState(() => _busy = true);
    await startTrip(context, ref, trip.id);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final live = plan.summary.startedAt.isNotEmpty;
    final now = ref.watch(clockProvider)();
    final day = todayOf(plan, now);
    final next = day == null || day.closed ? null : nextUp(day, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: HueCard(
        color: Hue.panel,
        radius: 18,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        onTap: _busy ? null : _tap,
        child: Row(
          children: [
            Expanded(
              child: Text(
                !live
                    ? 'Ready to go?'
                    : next == null
                    ? 'Today'
                    : 'Next: ${next.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(
                  15,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              live ? 'Open today' : 'Start trip',
              style: Hue.body(14, weight: FontWeight.w700, color: Hue.peach),
            ),
            const Icon(Icons.chevron_right_rounded, color: Hue.peach),
          ],
        ),
      ),
    );
  }
}
