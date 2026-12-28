import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../account/account_kit.dart';
import '../creator_studio/studio_api.dart' show refreshStudioTrips;
import 'add_booking_sheet.dart';
import 'day_parts.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'share_trip_sheet.dart';
import 'trip_photos.dart';

/// What a trip that is over is good for: planning the next one, for them or
/// for somebody else, and for a creator something to sell.
class MoreFromTrip extends ConsumerWidget {
  const MoreFromTrip({super.key, required this.plan});
  final PlanView plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = plan.summary;
    final owner = s.share.role == 'owner';
    final creator = ref.watch(sessionProvider).value?.isCreator ?? false;
    return HueGroup(
      title: 'Use this trip again',
      children: [
        HueRow(
          icon: Icons.replay_rounded,
          title: owner ? 'Plan it again' : 'Use it for your own trip',
          sub: 'The same days and stays, on new dates',
          onTap: () => planAgain(context, ref, plan),
        ),
        if (owner)
          HueRow(
            icon: Icons.ios_share_rounded,
            title: 'Let someone plan from it',
            sub: 'They see your days and stays, never your codes',
            onTap: () => showShareTrip(context, s.id, past: true),
          ),
        if (owner && creator)
          HueRow(
            icon: Icons.storefront_outlined,
            title: 'Sell it as an itinerary',
            sub: 'Your days, your story and your photos',
            onTap: () => showSellTrip(context, ref, plan),
          ),
      ],
    );
  }
}

/// A new trip with the same days. Dates now or later.
Future<void> planAgain(
  BuildContext context,
  WidgetRef ref,
  PlanView plan,
) async {
  final dated = await showHueSheet<bool>(
    context,
    title: 'Use it for a new trip',
    sub: plan.summary.title,
    builder: (c, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'You get the places, stays, rides and notes of each day. Flights from home, prices, codes and tickets stay behind.',
          style: Hue.body(14, color: Hue.ink2, height: 1.45),
        ),
        const SizedBox(height: 18),
        HueButton(
          'Pick the first day',
          icon: Icons.calendar_month_outlined,
          onPressed: () => Navigator.of(c).pop(true),
        ),
        const SizedBox(height: 10),
        HueButton(
          'Without dates for now',
          secondary: true,
          onPressed: () => Navigator.of(c).pop(false),
        ),
      ],
    ),
  );
  if (dated == null || !context.mounted) return;
  DateTime? start;
  if (dated) {
    final now = DateTime.now();
    start = await showHueDate(
      context,
      title: 'Which date is Day 1?',
      sub: 'The rest of the ${plan.lastDay} days follow from it.',
      first: DateTime(now.year, now.month, now.day),
      last: DateTime(now.year + 2, now.month, now.day),
      span: plan.lastDay,
    );
    if (start == null || !context.mounted) return;
  }
  try {
    final made = await ref
        .read(plannerRepositoryProvider)
        .copyPlan(plan.summary.id, start: start);
    ref.invalidate(myPlansProvider);
    if (!context.mounted) return;
    hueToast(context, 'Your new trip is ready');
    context.push('/trips/plan/${made.summary.id}');
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}

/// The way there, home or between two places of a trip they made: which one it
/// was, and nothing to compare or book.
Future<void> askHowItWas(
  BuildContext context,
  WidgetRef ref,
  PlanView plan,
  PlanTodo t,
) async {
  Future<void> ticket(String kind) =>
      showAddBooking(context, ref, plan, kind: kind, day: t.day);
  if (t.kind == 'Flight' && !t.byLand) return ticket('Flight');
  final ways = t.kind == 'Flight'
      ? t.modes
      : const ['Flight', 'Train', 'Bus', 'Ferry', 'Taxi', 'Drive'];
  final way = await showHueSheet<String>(
    context,
    title: missingTitle(t, plan),
    builder: (c, _) => HueChipWrap(
      options: [for (final w in ways) _wayNames[w] ?? w],
      isSelected: (_) => false,
      onTap: (name) => Navigator.of(
        c,
      ).pop(ways.firstWhere((w) => (_wayNames[w] ?? w) == name)),
    ),
  );
  if (way == null || !context.mounted) return;
  if (const {'Flight', 'Train', 'Ferry'}.contains(way)) return ticket(way);
  final trip = ref.read(planProvider(plan.summary.id).notifier);
  try {
    if (t.kind == 'Flight') {
      await trip.setJourney(t.leg, way, booked: true);
    } else {
      await trip.addItem({
        'day': t.day,
        'kind': 'Commute',
        'title': way == 'Drive'
            ? 'Drove from ${t.from} to ${t.place}'
            : '$way from ${t.from} to ${t.place}',
        'source': 'search',
      });
    }
    if (context.mounted) hueToast(context, 'Added to day ${t.day}');
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}

const _wayNames = {'Drive': 'By car'};

/// A question about what is not written down of a trip they made.
String missingTitle(PlanTodo t, PlanView plan) => switch (t.kind) {
  'Flight' when t.leg == 'home' || t.place == 'home' =>
    'How did you get home?',
  'Flight' => 'How did you get to ${t.place}?',
  'Stay' => 'Where did you stay in ${t.place}?',
  _ => 'How did you get from ${t.from} to ${t.place}?',
};

// ───────────────────────────── Selling it ─────────────────────────────

/// Makes a draft of a past trip on the creator's side, then opens it.
Future<void> showSellTrip(
  BuildContext context,
  WidgetRef ref,
  PlanView plan,
) async {
  final made = await showHueSheet<PlanView>(
    context,
    title: 'Sell it as an itinerary',
    sub: 'A draft first. Nobody sees it until you publish it.',
    builder: (_, _) => _SellTrip(plan: plan),
  );
  if (made == null || !context.mounted) return;
  refreshStudioTrips(ref);
  hueToast(context, 'Your draft is ready. Read it through, then publish');
  context.push('/trips/plan/${made.summary.id}');
}

class _SellTrip extends ConsumerStatefulWidget {
  const _SellTrip({required this.plan});
  final PlanView plan;

  @override
  ConsumerState<_SellTrip> createState() => _SellTripState();
}

class _SellTripState extends ConsumerState<_SellTrip> {
  static const _most = 5;
  final _photos = <String>[];
  bool _story = true;
  bool _busy = false;
  String _error = '';

  Future<void> _make() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final made = await ref
          .read(plannerRepositoryProvider)
          .sellTrip(widget.plan.summary.id, story: _story, photos: _photos);
      if (mounted) Navigator.of(context).pop(made);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = hueError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final photos = [
      for (final p
          in ref
                  .watch(journalProvider(plan.summary.id))
                  .asData
                  ?.value
                  .photos ??
              const <TripPhoto>[])
        if (p.mine) p,
    ];
    final written = plan.days.where((d) => d.line.isNotEmpty).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Your places, stays and rides go in. Your notes become tips. Flights from home, prices, codes and tickets never do.',
          style: Hue.body(14, color: Hue.ink2, height: 1.45),
        ),
        const SizedBox(height: 12),
        if (written > 0)
          HueSwitchRow(
            title: 'Add your story',
            sub:
                'What you wrote about $written ${written == 1 ? 'day' : 'days'}. You can change it later.',
            value: _story,
            onChanged: (on) => setState(() => _story = on),
          )
        else
          Text(
            'Write your journal first and its story comes along. Buyers like to know how it went.',
            style: Hue.body(13, color: Hue.muted, height: 1.45),
          ),
        if (photos.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            _photos.isEmpty
                ? 'Pick up to $_most photos for the page'
                : '${_photos.length} of $_most photos. The first is the cover',
            style: Hue.body(14, weight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: photos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _pick(photos[i]),
            ),
          ),
        ],
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_error, style: Hue.body(13, color: Hue.warn, height: 1.4)),
        ],
        const SizedBox(height: 18),
        HueButton('Make the draft', busy: _busy, onPressed: _make),
      ],
    );
  }

  Widget _pick(TripPhoto p) {
    final at = _photos.indexOf(p.id);
    return Semantics(
      selected: at >= 0,
      child: Stack(
        children: [
          SizedBox(
            width: 92,
            height: 92,
            child: PhotoTile(
              photo: p,
              size: 92,
              onTap: () => setState(() {
                if (at >= 0) {
                  _photos.removeAt(at);
                } else if (_photos.length < _most) {
                  _photos.add(p.id);
                }
              }),
            ),
          ),
          if (at >= 0)
            Positioned(
              right: 6,
              top: 6,
              child: IgnorePointer(child: NumberDisc('${at + 1}')),
            ),
        ],
      ),
    );
  }
}

/// On the creator's side: the trips they took, to start an itinerary from.
Future<void> pickTripToSell(BuildContext context, WidgetRef ref) async {
  final id = await showHueSheet<String>(
    context,
    title: 'Start from a trip you took',
    sub: 'Its days, stays and notes are filled in already.',
    builder: (c, _) => Consumer(
      builder: (_, ref, _) => ref
          .watch(myPlansProvider)
          .when(
            loading: () => const HueLoading(height: 160),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(myPlansProvider),
            ),
            data: (all) {
              final past = [
                for (final p in all)
                  if (p.isOver() && p.share.role == 'owner') p,
              ];
              if (past.isEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'No past trips yet. Add one with its dates, then come back here.',
                      style: Hue.body(14, color: Hue.ink2, height: 1.45),
                    ),
                    const SizedBox(height: 16),
                    HueButton(
                      'Add a past trip',
                      onPressed: () => Navigator.of(c).pop('new'),
                    ),
                  ],
                );
              }
              return HueGroup(
                children: [
                  for (final p in past)
                    HueRow(
                      icon: Icons.history_rounded,
                      title: p.title,
                      sub: p.dateRange,
                      onTap: () => Navigator.of(c).pop(p.id),
                    ),
                ],
              );
            },
          ),
    ),
  );
  if (id == null || !context.mounted) return;
  if (id == 'new') {
    context.push('/trips/new?past=1');
    return;
  }
  try {
    final plan = await ref.read(plannerRepositoryProvider).plan(id);
    if (context.mounted) await showSellTrip(context, ref, plan);
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}
