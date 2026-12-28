import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import 'airport_ride.dart';
import 'ask_sheet.dart';
import 'day_parts.dart';
import 'on_the_way.dart';
import 'plan_extras.dart' show showItemSheet;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'say_it.dart';
import 'travel_booking.dart' show planDayOptions;
import 'trip_mode.dart';
import 'trip_offline.dart';
import 'trip_photos.dart';
import 'trip_reminders.dart';

/// The trip, today: what is next, how to get there, and what is left.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen>
    with WidgetsBindingObserver {
  Timer? _minute;
  bool _awake = true;

  /// Ticks that are still being saved, shown at once.
  final _saving = <String, String>{};

  PlanController get _plan => ref.read(planProvider(widget.planId).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // "Next up" goes by the clock, and others on the trip tick things too.
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!_awake || !mounted) return;
      setState(() {});
      final plan = ref.read(planProvider(widget.planId)).asData?.value;
      if (plan?.summary.share.shared ?? false) _plan.refreshQuietly();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _awake = state == AppLifecycleState.resumed;
    if (_awake && ref.read(planProvider(widget.planId)).hasValue) {
      setState(() {});
      _plan.refreshQuietly();
      // The links to the pictures work for a few hours.
      if (ref.exists(journalProvider(widget.planId))) {
        ref.read(journalProvider(widget.planId).notifier).refreshQuietly();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _minute?.cancel();
    super.dispose();
  }

  String _visit(PlanItem i) => _saving[i.id] ?? i.visit;

  Future<void> _mark(PlanItem item, String state) async {
    HapticFeedback.selectionClick();
    final before = item.visit;
    setState(() => _saving[item.id] = state);
    try {
      await _plan.setVisit(item.id, state);
      if (!mounted || state.isEmpty) return;
      hueToast(
        context,
        state == 'skipped'
            ? 'Skipped ${item.title}'
            : item.isPlace
            ? 'Visited ${item.title}'
            : '${item.title} is done',
        action: 'Undo',
        onAction: () {
          if (mounted) _mark(item, before);
        },
      );
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _saving.remove(item.id));
    }
  }

  Future<void> _move(PlanView plan, PlanItem item) async {
    final to = await pickLaterDay(context, plan, item);
    if (to == null || !mounted) return;
    try {
      await _plan.patchItem(item.id, {'day': to});
      if (!mounted) return;
      hueToast(
        context,
        item.done
            ? 'Moved to day $to. The booking itself has not changed'
            : 'Moved to day $to',
        action: 'Undo',
        onAction: () async {
          try {
            await _plan.patchItem(item.id, {'day': item.day});
          } catch (e) {
            if (mounted) hueToast(context, hueError(e));
          }
        },
      );
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _unstart() async {
    try {
      await _plan.start(false);
      if (!mounted) return;
      hueToast(context, 'Trip is not started any more');
      _back();
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _remind(bool on) async {
    var ok = false;
    try {
      ok = await ref.read(remindersProvider.notifier).turn(on);
    } catch (_) {}
    if (!mounted) return;
    hueToast(
      context,
      !ok
          ? 'Allow notifications for TravelHues in the settings of your phone'
          : on
          ? 'Reminders are on'
          : 'No reminders',
    );
  }

  void _back() => context.canPop() ? context.pop() : context.go('/');

  void _details(PlanItem item, {bool booking = false}) =>
      showItemSheet(context, ref, widget.planId, item.id, booking: booking);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(planProvider(widget.planId));
    final plan = async.asData?.value;
    final now = ref.watch(clockProvider)();
    final day = plan == null ? null : todayOf(plan, now);
    if (plan == null || day == null) {
      return HuePage(
        back: true,
        onBack: _back,
        title: 'Today',
        children: [
          if (async.hasError)
            HueError(
              error: async.error!,
              onRetry: () => ref.invalidate(planProvider(widget.planId)),
            )
          else if (plan == null) ...[
            const HueLoading(height: 220),
            const HueLoading(height: 160),
          ] else
            Text('This trip has no days yet', style: Hue.body(15)),
        ],
      );
    }
    final trip = plan.summary;
    final today = ymd(now);
    final before = day.date.compareTo(today) > 0;
    final over = trip.ended || day.date.compareTo(today) < 0;
    final started = trip.startedAt.isNotEmpty;
    final canTick = plan.canEdit && started && !before;
    final next = over || day.closed ? null : nextUp(day, now, visit: _visit);
    final forgotten = started && !trip.ended ? forgottenDay(plan, now) : null;
    final rest = [
      for (final i in day.items)
        if (i.id != next?.id) i,
    ];
    final stay = day.leaves != null
        ? day.sleeps
        : day.last || day.overnight.isNotEmpty
        ? ''
        : day.stay;
    final stayItem = plan.days
        .expand((d) => d.items)
        .where((i) => i.kind == 'Stay' && i.title == day.stay)
        .firstOrNull;
    final reminders = ref.watch(remindersProvider);
    final canRemind =
        started && !trip.ended && ref.watch(reminderPhoneProvider).available;
    final left = day.items.where((i) => i.isPlace && _visit(i).isEmpty).length;
    return HuePage(
      back: true,
      onBack: _back,
      title: over
          ? trip.title
          : before
          ? 'Tomorrow'
          : 'Today',
      sub: over
          ? trip.dateRange
          : 'Day ${day.n} of ${plan.days.length}, ${day.where}',
      onRefresh: () => _plan.refreshQuietly(),
      actions: [
        if (!over) ...[
          HueRoundButton(
            icon: Icons.support_rounded,
            label: 'Help',
            onTap: () => context.push('/trips/plan/${widget.planId}/help'),
          ),
          const SizedBox(width: 8),
        ],
        HueRoundButton(
          icon: Icons.calendar_view_day_outlined,
          label: 'Whole trip',
          onTap: () =>
              context.push('/trips/plan/${widget.planId}?day=${day.n}'),
        ),
        if (started && !trip.ended && (plan.canEdit || canRemind))
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: Icon(Icons.more_horiz_rounded, color: Hue.ink),
            onSelected: (v) =>
                v == 'stop' ? _unstart() : _remind(reminders.value != true),
            itemBuilder: (_) => [
              if (canRemind)
                PopupMenuItem(
                  value: 'remind',
                  child: Text(
                    reminders.value == true
                        ? 'Turn reminders off'
                        : 'Turn reminders on',
                  ),
                ),
              if (plan.canEdit)
                const PopupMenuItem(
                  value: 'stop',
                  child: Text('Undo Start trip'),
                ),
            ],
          ),
      ],
      children: [
        if (OfflineNote.shows(ref))
          OfflineNote(key: const ValueKey('offline'), planId: widget.planId),
        if (trip.ended)
          _Finished(plan: plan, onJournal: plan.canEdit ? _journal : null),
        if (forgotten != null && plan.canEdit)
          _LineCard(
            key: const ValueKey('forgotten'),
            title: forgotten.last
                ? 'Your last day is still open'
                : 'Day ${forgotten.n} is still open',
            sub: 'Add what you saw while you remember it',
            onTap: () => _close(forgotten.n),
          ),
        if (!over)
          if (next != null)
            _NextCard(
              key: ValueKey('next ${next.id}'),
              item: next,
              day: day,
              label: before
                  ? 'First up'
                  : isNow(next, day, now)
                  ? 'Now'
                  : 'Next up',
              hop: day.hops.where((h) => h.to == next.id).firstOrNull,
              onDetails: () => _details(next),
              onBooking: () => _details(next, booking: true),
              onRide: () => showAirportRide(context, ref, widget.planId, next),
              onVisited: canTick ? () => _mark(next, 'visited') : null,
              onSkip: canTick ? () => _mark(next, 'skipped') : null,
              onMove: canTick && next.isPlace && !day.last
                  ? () => _move(plan, next)
                  : null,
            )
          else
            HueCard(
              key: const ValueKey('free'),
              color: Hue.mint,
              child: Text(
                day.closed
                    ? 'Day ${day.n} is closed. See you tomorrow.'
                    : day.homeward
                    ? 'You get home today. We hope it was a good one.'
                    : day.items.isEmpty
                    ? 'A free day in ${day.place}. Ask Niya for ideas.'
                    : 'Nothing more planned today. Enjoy ${day.place}.',
                style: Hue.body(15, color: Hue.green, height: 1.45),
              ),
            ),
        if (canRemind && reminders.hasValue && reminders.value == null)
          _RemindCard(
            key: const ValueKey('remind'),
            onYes: () => _remind(true),
            onNo: () => _remind(false),
          ),
        if (!over && rest.isNotEmpty)
          Column(
            key: const ValueKey('rest'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HueSectionHeader(before ? 'Also on day 1' : 'Also today'),
              const SizedBox(height: 8),
              HueCard(
                padding: const EdgeInsets.fromLTRB(6, 2, 14, 2),
                child: Column(
                  children: [
                    for (final (n, i) in rest.indexed) ...[
                      if (n > 0) Divider(height: 1, color: Hue.hair),
                      _TodayRow(
                        item: i,
                        visit: _visit(i),
                        onTick: canTick && i.kind != 'Note'
                            ? () => _mark(i, _visit(i).isEmpty ? 'visited' : '')
                            : null,
                        onTap: () => _details(i),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        if (!over && stay.isNotEmpty)
          TonightCard(
            key: const ValueKey('tonight'),
            stay: stay,
            onTap: stayItem == null ? null : () => _details(stayItem),
          ),
        if (!over && day.leaves != null)
          LeavesTonight(
            key: const ValueKey('leaves'),
            plan: plan,
            day: day,
            onTap: (id) {
              final item = plan.days
                  .expand((d) => d.items)
                  .where((i) => i.id == id)
                  .firstOrNull;
              if (item != null) _details(item);
            },
          ),
        if (!over && plan.canEdit)
          Column(
            key: const ValueKey('ask'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HueButton(
                'Ask Niya',
                icon: Icons.auto_awesome_rounded,
                secondary: true,
                onPressed: () => showAskTrip(context, plan, day: day.n),
              ),
              if (canTick) ...[
                const SizedBox(height: 10),
                HueChipWrap(
                  options: onTheWayQuestions,
                  isSelected: (_) => false,
                  onTap: (q) =>
                      showAskTrip(context, plan, day: day.n, question: q),
                ),
              ],
            ],
          ),
        if (plan.canEdit && !before && !over)
          DayPhotos(
            key: const ValueKey('photos'),
            planId: widget.planId,
            day: day.n,
            title: 'Photos of today',
            action: 'Journal',
            onAction: _journal,
          ),
        if (canTick && !over && !day.homeward)
          _LineCard(
            key: const ValueKey('close'),
            title: day.closed
                ? 'Look back at day ${day.n}'
                : day.last
                ? 'Finish the trip'
                : 'Close day ${day.n}',
            sub: day.closed
                ? (day.line.isEmpty ? 'Change what you saw' : day.line)
                : left == 0
                ? 'Keep a line about today'
                : '$left ${left == 1 ? 'place' : 'places'} not ticked yet',
            onTap: () => _close(day.n),
          ),
        if (!over && !day.homeward)
          SayIt(key: const ValueKey('say'), country: plan.countryOn(day)),
        if (started && plan.days.any((d) => d.date.compareTo(today) < 0))
          _PastDays(
            key: const ValueKey('past'),
            days: [
              for (final d in plan.days)
                if (!d.homeward &&
                    (d.date.compareTo(today) < 0 || (trip.ended && d.closed)))
                  d,
            ],
            onTap: plan.canEdit ? _close : null,
          ),
      ],
    );
  }

  void _journal() => context.push('/trips/plan/${widget.planId}/journal');

  void _close(int n) => context.push('/trips/plan/${widget.planId}/close/$n');
}

/// The days [item] can still go to: after its own, and not in the past.
List<PlanDay> laterDays(PlanView plan, int from, DateTime now) => [
  for (final d in plan.days)
    if (d.n > from && !d.homeward && d.date.compareTo(ymd(now)) >= 0) d,
];

/// Null: they changed their mind.
Future<int?> pickLaterDay(BuildContext context, PlanView plan, PlanItem item) {
  final days = laterDays(
    plan,
    item.day,
    ProviderScope.containerOf(context).read(clockProvider)(),
  );
  return showHueSheet<int>(
    context,
    title: 'Which day?',
    sub: item.title,
    builder: (c, _) => HueDayPicker(
      days: planDayOptions(days),
      value: 0,
      onChanged: (n) => Navigator.of(c).pop(n),
    ),
  );
}

class _NextCard extends StatelessWidget {
  const _NextCard({
    super.key,
    required this.item,
    required this.day,
    required this.label,
    required this.hop,
    required this.onDetails,
    required this.onBooking,
    required this.onRide,
    this.onVisited,
    this.onSkip,
    this.onMove,
  });
  final PlanItem item;
  final PlanDay day;
  final String label;
  final Hop? hop;
  final VoidCallback onDetails;
  final VoidCallback onBooking;
  final VoidCallback onRide;
  final VoidCallback? onVisited;
  final VoidCallback? onSkip;
  final VoidCallback? onMove;

  @override
  Widget build(BuildContext context) {
    final way = hop?.options.firstOrNull;
    final url = directionsTo(item, day);
    final tickets = item.files.length + item.savedLinks.length;
    Widget small(String text, VoidCallback? onTap) => TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: Hue.ink2,
      ),
      child: Text(text, style: Hue.body(14, weight: FontWeight.w600)),
    );
    return HueCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      onTap: onDetails,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  [label, item.time].where((e) => e.isNotEmpty).join(', '),
                  style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
                ),
              ),
              KindMark(item.mark, size: 36),
            ],
          ),
          const SizedBox(height: 4),
          Text(item.title, style: Hue.display(24)),
          if (item.sub.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                item.sub,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(14, color: Hue.muted, height: 1.4),
              ),
            ),
          if (item.ride != null || way != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                item.ride != null
                    ? 'Be at ${item.ride!.name} airport${airportBy(item.ride!)}'
                    : '${way!.mode}, ${way.sub}',
                style: Hue.body(14, color: Hue.ink2, height: 1.4),
              ),
            ),
          if (item.confirmation.isNotEmpty || tickets > 0) ...[
            const SizedBox(height: 12),
            Material(
              color: Hue.mint,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onBooking,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.confirmation_number_outlined,
                        size: 20,
                        color: Hue.green,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          [
                            if (item.confirmation.isNotEmpty)
                              'Code ${item.confirmation}',
                            if (tickets > 0)
                              '$tickets ${tickets == 1 ? 'ticket' : 'tickets'}',
                          ].join(', '),
                          style: Hue.body(
                            14,
                            weight: FontWeight.w700,
                            color: Hue.green,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: Hue.green),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              if (item.ride != null)
                Expanded(
                  child: HueButton('Ride to the airport', onPressed: onRide),
                )
              else if (url != null)
                Expanded(
                  child: HueButton(
                    'Directions',
                    onPressed: () => openDirections(context, url),
                  ),
                ),
              if (onVisited != null) ...[
                if (item.ride != null || url != null) const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: HueButton(
                      item.isPlace ? 'Visited' : 'Done',
                      icon: Icons.check_rounded,
                      secondary: true,
                      onPressed: onVisited,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (onSkip != null || onMove != null)
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                if (onSkip != null) small('Skip', onSkip),
                if (onMove != null) small('Another day', onMove),
              ],
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _TodayRow extends StatelessWidget {
  const _TodayRow({
    required this.item,
    required this.visit,
    required this.onTick,
    required this.onTap,
  });
  final PlanItem item;
  final String visit;
  final VoidCallback? onTick;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final skipped = visit == 'skipped';
    final word = visit.isEmpty
        ? ''
        : skipped
        ? 'Skipped'
        : item.isPlace
        ? 'Visited'
        : 'Done';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            if (onTick == null)
              SizedBox(
                width: 48,
                height: 48,
                child: Center(child: KindMark(item.mark, size: 34)),
              )
            else
              IconButton(
                tooltip: visit.isEmpty
                    ? 'Mark done: ${item.title}'
                    : 'Clear: ${item.title}',
                onPressed: onTick,
                icon: skipped
                    ? Icon(
                        Icons.remove_circle_outline_rounded,
                        color: Hue.muted,
                      )
                    : HueTick(
                        done: visit == 'visited',
                        color: Hue.green,
                        offColor: Hue.link,
                        size: 26,
                      ),
              ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      15,
                      weight: FontWeight.w700,
                      color: visit.isEmpty ? Hue.ink : Hue.muted,
                      height: 1.3,
                    ),
                  ),
                  if (item.time.isNotEmpty || word.isNotEmpty)
                    Text(
                      [item.time, word].where((e) => e.isNotEmpty).join(', '),
                      style: Hue.body(13, color: Hue.muted),
                    ),
                ],
              ),
            ),
            if (item.done)
              Icon(
                Icons.confirmation_number_outlined,
                size: 20,
                color: Hue.green,
                semanticLabel: 'Booked',
              ),
          ],
        ),
      ),
    );
  }
}

/// Asked once per phone, when it makes sense.
class _RemindCard extends StatelessWidget {
  const _RemindCard({super.key, required this.onYes, required this.onNo});
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.mint,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Shall we remind you?',
          style: Hue.body(16, weight: FontWeight.w700, color: Hue.green),
        ),
        const SizedBox(height: 2),
        Text(
          'In the morning, before what you booked, and to close the day.',
          style: Hue.body(14, color: Hue.green, height: 1.4),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (final (text, tap) in [
              ('No thanks', onNo),
              ('Remind me', onYes),
            ])
              TextButton(
                onPressed: tap,
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                child: Text(
                  text,
                  style: Hue.body(
                    14,
                    weight: FontWeight.w700,
                    color: Hue.green,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _LineCard extends StatelessWidget {
  const _LineCard({
    super.key,
    required this.title,
    required this.sub,
    required this.onTap,
  });
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.sand,
    padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
    onTap: onTap,
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.body(16, weight: FontWeight.w700)),
              Text(
                sub,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(14, color: Hue.muted),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: Hue.ink),
      ],
    ),
  );
}

/// The days so far. A tap closes one that was forgotten, or changes it.
class _PastDays extends StatelessWidget {
  const _PastDays({super.key, required this.days, required this.onTap});
  final List<PlanDay> days;
  final void Function(int n)? onTap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const HueSectionHeader('Your days so far'),
      const SizedBox(height: 8),
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: Column(
          children: [
            for (final (i, d) in days.reversed.indexed) ...[
              if (i > 0) Divider(height: 1, color: Hue.hair),
              InkWell(
                onTap: onTap == null ? null : () => onTap!(d.n),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      NumberDisc('${d.n}'),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          d.line.isEmpty ? dayTitle(d) : d.line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(14, height: 1.4),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        d.closed ? 'Closed' : 'Not closed',
                        style: Hue.body(
                          13,
                          weight: FontWeight.w600,
                          color: d.closed ? Hue.green : Hue.link,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

class _Finished extends StatelessWidget {
  const _Finished({required this.plan, required this.onJournal});
  final PlanView plan;
  final VoidCallback? onJournal;

  @override
  Widget build(BuildContext context) {
    final seen = plan.days
        .expand((d) => d.items)
        .where((i) => i.isPlace && i.visit == 'visited')
        .length;
    return HueCard(
      color: Hue.panel,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Trip finished', style: Hue.display(24, color: Colors.white)),
          const SizedBox(height: 4),
          Text(
            seen == 0
                ? '${plan.days.length} days in ${plan.summary.where}. Everything about it is kept in your journal.'
                : '$seen ${seen == 1 ? 'place' : 'places'} in ${plan.days.length} days. Everything about it is kept in your journal.',
            style: Hue.body(14, color: Colors.white, height: 1.45),
          ),
          if (onJournal != null) ...[
            const SizedBox(height: 14),
            HueButton('Open your journal', onPressed: onJournal),
          ],
        ],
      ),
    );
  }
}
