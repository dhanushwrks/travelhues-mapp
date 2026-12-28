import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'plan_steps.dart' show skippedStepsProvider;
import 'planner_models.dart';
import 'planner_repository.dart';

/// Nights spent travelling, what arrives in the morning, and what to do when
/// the room is not ready yet.

/// The end of a day they leave after midnight: when, and that no hotel is
/// needed. A tap opens the ticket.
class LeavesTonight extends StatelessWidget {
  const LeavesTonight({
    super.key,
    required this.plan,
    required this.day,
    this.onTap,
  });
  final PlanView plan;
  final PlanDay day;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final leave = day.leaves!;
    final over = plan.summary.isOver();
    final what = leave.kind == 'Commute' ? 'bus' : leave.kind.toLowerCase();
    final ride = plan.days
        .expand((d) => d.items)
        .where((i) => i.id == leave.itemId)
        .firstOrNull
        ?.ride;
    return _Night(
      title: 'Your $what ${over ? 'left' : 'leaves'} at ${leave.time}',
      sub: [
        if (!over && ride != null && ride.beThereBy.isNotEmpty)
          'Be at ${ride.name} airport by ${ride.beThereBy}.',
        // One they kept until then is on the day itself.
        if (day.sleeps.isEmpty)
          over ? 'You slept on the way.' : 'No hotel needed tonight.',
      ].join(' '),
      onTap: onTap == null ? null : () => onTap!(leave.itemId),
    );
  }
}

/// The end of a day whose night is spent on the way.
class NightOnTheWay extends StatelessWidget {
  const NightOnTheWay({super.key, required this.to});
  final String to;

  @override
  Widget build(BuildContext context) => _Night(
    title: 'Overnight to $to',
    sub: 'You sleep on the way. No hotel needed.',
  );
}

class _Night extends StatelessWidget {
  const _Night({required this.title, required this.sub, this.onTap});
  final String title;
  final String sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Hue.panel,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(
              Icons.nights_stay_rounded,
              size: 20,
              color: Colors.white,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Hue.body(
                      14,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      style: Hue.body(13, color: Colors.white, height: 1.35),
                    ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: Colors.white,
              ),
          ],
        ),
      ),
    ),
  );
}

/// What gets in that morning. A tap opens the booking.
class MorningArrivals extends StatelessWidget {
  const MorningArrivals({super.key, required this.day, this.onTap});
  final PlanDay day;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final a in day.arrivals)
        InkWell(
          onTap: onTap == null ? null : () => onTap!(a.itemId),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.wb_twilight_rounded,
                  size: 20,
                  color: Hue.link,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    a.airport.isEmpty
                        ? '${a.time.isEmpty ? 'You arrive' : 'You arrive at ${a.time}'}: ${a.title}'
                        : '${a.time.isEmpty ? 'You land' : 'You land at ${a.time}'}, ${a.airport}: ${a.title}',
                    style: Hue.body(14, color: Hue.ink2, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

/// One question about a night on the way or an early landing, answered with a
/// tap. Closing it keeps it closed on this phone.
class NudgeCard extends ConsumerStatefulWidget {
  const NudgeCard({
    super.key,
    required this.planId,
    required this.nudge,
    this.margin = const EdgeInsets.only(top: 10),
  });

  /// Gone with the card.
  final EdgeInsets margin;
  final String planId;
  final TripNudge nudge;

  @override
  ConsumerState<NudgeCard> createState() => _NudgeCardState();
}

class _NudgeCardState extends ConsumerState<NudgeCard> {
  int _busy = -1;

  Future<void> _do(int i) async {
    final n = widget.nudge;
    setState(() => _busy = i);
    try {
      await ref
          .read(planProvider(widget.planId).notifier)
          .setStop(n.stopId, n.actions[i].body);
      ref.invalidate(dayOffersProvider);
      if (mounted) hueToast(context, 'Your trip is updated');
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = -1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.nudge;
    final skipped = ref.watch(skippedStepsProvider(widget.planId)).asData;
    if (skipped == null || skipped.value.contains(n.id)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: widget.margin,
      child: HueCard(
        color: Hue.sand,
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    n.title,
                    style: Hue.body(15, weight: FontWeight.w700, height: 1.3),
                  ),
                ),
                IconButton(
                  tooltip: 'Close: ${n.title}',
                  onPressed: () => ref
                      .read(skippedStepsProvider(widget.planId).notifier)
                      .skip(n.id),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: Hue.muted,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                n.sub,
                style: Hue.body(13, color: Hue.ink2, height: 1.4),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, a) in n.actions.indexed)
                  HueButton(
                    a.label,
                    expand: false,
                    secondary: i > 0,
                    busy: _busy == i,
                    onPressed: _busy >= 0 ? null : () => _do(i),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
