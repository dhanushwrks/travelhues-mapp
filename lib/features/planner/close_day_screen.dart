import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'today_screen.dart' show laterDays, pickLaterDay;
import 'trip_mode.dart';
import 'trip_photos.dart';

/// The end of a day: what they saw, what goes to another day, one line to keep.
/// Nothing on it has to be filled in.
class CloseDayScreen extends ConsumerStatefulWidget {
  const CloseDayScreen({super.key, required this.planId, required this.day});
  final String planId;
  final int day;

  @override
  ConsumerState<CloseDayScreen> createState() => _CloseDayScreenState();
}

class _CloseDayScreenState extends ConsumerState<CloseDayScreen> {
  final _line = TextEditingController();

  /// What they chose here: `visited`, `skipped`, empty, or a day to move it to.
  final _picked = <String, Object>{};
  bool _filled = false;
  bool _busy = false;

  /// The trip was over before anybody started it: nothing to close or finish,
  /// only something to write down.
  bool _lookingBack(PlanView plan) =>
      plan.summary.startedAt.isEmpty &&
      plan.summary.isOver(ref.read(clockProvider)());

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  Object _of(PlanItem i) => _picked[i.id] ?? i.visit;

  void _pick(PlanItem i, Object value) {
    HapticFeedback.selectionClick();
    setState(() => _picked[i.id] = _of(i) == value ? '' : value);
  }

  void _back() {
    if (context.canPop()) return context.pop();
    final plan = ref.read(planProvider(widget.planId)).asData?.value;
    final page = plan != null && _lookingBack(plan) ? 'journal' : 'today';
    context.go('/trips/plan/${widget.planId}/$page');
  }

  Future<void> _save(PlanView plan, PlanDay day) async {
    final places = day.items.where((i) => i.isPlace).toList();
    final plans = ref.read(planProvider(widget.planId).notifier);
    setState(() => _busy = true);
    try {
      // A tick that was taken off here is not part of closing the day.
      for (final i in places) {
        if (_of(i) == '' && i.visit.isNotEmpty) await plans.setVisit(i.id, '');
      }
      await plans.closeDay(day.n, {
        'line': _line.text.trim(),
        'visited': [
          for (final i in places)
            if (_of(i) == 'visited') i.id,
        ],
        'skipped': [
          for (final i in places)
            if (_of(i) == 'skipped') i.id,
        ],
        'moved': [
          for (final i in places)
            if (_of(i) case final int to) {'id': i.id, 'day': to},
        ],
      });
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      hueToast(
        context,
        day.closed || _lookingBack(plan)
            ? 'Saved'
            : day.last
            ? 'Trip finished. Your days are kept'
            : 'Day ${day.n} closed',
      );
      _back();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        hueToast(context, hueError(e));
      }
    }
  }

  Future<void> _reopen(int n) async {
    setState(() => _busy = true);
    try {
      await ref.read(planProvider(widget.planId).notifier).reopenDay(n);
      if (!mounted) return;
      hueToast(context, 'Day $n is open again');
      _back();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        hueToast(context, hueError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(planProvider(widget.planId));
    final plan = async.asData?.value;
    final day = plan?.days.where((d) => d.n == widget.day).firstOrNull;
    if (plan == null || day == null) {
      return HuePage(
        back: true,
        onBack: _back,
        title: 'Close the day',
        children: [
          if (async.hasError)
            HueError(
              error: async.error!,
              onRetry: () => ref.invalidate(planProvider(widget.planId)),
            )
          else if (plan == null)
            const HueLoading(height: 220)
          else
            Text('That day is not on this trip', style: Hue.body(15)),
        ],
      );
    }
    if (!_filled) {
      _filled = true;
      _line.text = day.line;
    }
    final now = ref.watch(clockProvider)();
    final places = day.items.where((i) => i.isPlace).toList();
    final later = laterDays(plan, day.n, now);
    final kept = day.closed || _lookingBack(plan);
    final next = plan.days.where((d) => d.n == day.n + 1).firstOrNull;
    return HuePage(
      back: true,
      onBack: _back,
      title: kept
          ? 'Day ${day.n}'
          : day.last
          ? 'Finish the trip'
          : 'Close day ${day.n}',
      sub: [day.label, day.where].where((e) => e.isNotEmpty).join(', '),
      footer: HueButton(
        kept
            ? 'Save'
            : day.last
            ? 'Finish the trip'
            : 'Close day ${day.n}',
        busy: _busy,
        onPressed: plan.canEdit ? () => _save(plan, day) : null,
      ),
      children: [
        if (places.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HueSectionHeader('What did you see?'),
              const SizedBox(height: 8),
              HueCard(
                padding: const EdgeInsets.fromLTRB(6, 2, 14, 2),
                child: Column(
                  children: [
                    for (final (n, i) in places.indexed) ...[
                      if (n > 0) Divider(height: 1, color: Hue.hair),
                      _place(plan, i, later, now),
                    ],
                  ],
                ),
              ),
            ],
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HueSectionHeader(
              day.date == ymd(now)
                  ? 'One line about today'
                  : 'One line about the day',
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _line,
              maxLength: 500,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              style: Hue.body(15, height: 1.45),
              decoration: InputDecoration(
                hintText: 'What do you want to remember?',
                hintStyle: Hue.body(15, color: Hue.muted),
                counterText: '',
                filled: true,
                fillColor: Hue.white,
                contentPadding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                border: _border(Hue.line),
                enabledBorder: _border(Hue.line),
                focusedBorder: _border(Hue.link),
                suffixIcon: VoiceButton(controller: _line, maxLength: 500),
              ),
            ),
          ],
        ),
        if (plan.canEdit) DayPhotos(planId: widget.planId, day: day.n),
        if (next != null && !day.closed && next.date.compareTo(ymd(now)) > 0)
          _NextDayCard(day: next, now: now),
        if (day.closed && plan.canEdit && !_lookingBack(plan))
          TextButton(
            onPressed: _busy ? null : () => _reopen(day.n),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: Text(
              'Open this day again',
              style: Hue.body(14, weight: FontWeight.w600, color: Hue.link),
            ),
          ),
      ],
    );
  }

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: color),
  );

  Widget _place(PlanView plan, PlanItem i, List<PlanDay> later, DateTime now) {
    final chosen = _of(i);
    final seen = chosen == 'visited';
    final first = later.firstOrNull;
    final to = chosen is int ? chosen : null;
    String name(int n) {
      final date = plan.days.firstWhere((d) => d.n == n).date;
      return date == ymd(now)
          ? 'Today'
          : date == ymd(DateTime(now.year, now.month, now.day + 1))
          ? 'Tomorrow'
          : 'Day $n';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _pick(i, 'visited'),
            child: Semantics(
              checked: seen,
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: HueTick(
                        done: seen,
                        color: Hue.green,
                        offColor: Hue.link,
                        size: 26,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      i.title,
                      style: Hue.body(15, weight: FontWeight.w700, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!seen)
            Padding(
              padding: const EdgeInsets.only(left: 54, bottom: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (first != null)
                    HueChip(
                      name(first.n),
                      selected: to == first.n,
                      onTap: () => _pick(i, first.n),
                    ),
                  if (later.length > 1)
                    HueChip(
                      to != null && to != first!.n ? name(to) : 'Later',
                      selected: to != null && to != first!.n,
                      onTap: () async {
                        final n = await pickLaterDay(context, plan, i);
                        if (n != null && mounted) {
                          setState(() => _picked[i.id] = n);
                        }
                      },
                    ),
                  HueChip(
                    _lookingBack(plan) ? 'Did not go' : 'Skip',
                    selected: chosen == 'skipped',
                    onTap: () => _pick(i, 'skipped'),
                  ),
                  if (to != null && i.done)
                    Text(
                      'The booking itself does not move. Check with the seller.',
                      style: Hue.body(13, color: Hue.warn, height: 1.4),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The day after, at a glance.
class _NextDayCard extends StatelessWidget {
  const _NextDayCard({required this.day, required this.now});
  final PlanDay day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final things = [
      for (final i in day.items)
        if (i.kind != 'Note') i,
    ];
    final booked = things.where((i) => i.done).length;
    return HueCard(
      color: Hue.sand,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            day.date == ymd(DateTime(now.year, now.month, now.day + 1))
                ? 'Tomorrow, ${day.where}'
                : 'Day ${day.n}, ${day.where}',
            style: Hue.body(16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          if (things.isEmpty)
            Text('Nothing planned yet', style: Hue.body(14, color: Hue.muted)),
          for (final i in things.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [i.time, i.title].where((e) => e.isNotEmpty).join('  '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(14, height: 1.4),
              ),
            ),
          if (things.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'and ${things.length - 3} more',
                style: Hue.body(14, color: Hue.muted),
              ),
            ),
          if (booked > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$booked booked. The codes and tickets are in your plan.',
                style: Hue.body(14, color: Hue.green, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}
