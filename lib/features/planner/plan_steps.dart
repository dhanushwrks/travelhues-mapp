import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';

/// Steps the traveler skipped, per trip, kept on the phone.
final skippedStepsProvider = AsyncNotifierProvider.autoDispose
    .family<SkippedSteps, Set<String>, String>(SkippedSteps.new);

class SkippedSteps extends AsyncNotifier<Set<String>> {
  SkippedSteps(this.planId);
  final String planId;

  String get _key => 'plan_skipped_$planId';

  @override
  Future<Set<String>> build() async {
    try {
      final raw = await ref.read(secureStorageProvider).read(key: _key);
      return {...(raw ?? '').split('\n').where((e) => e.isNotEmpty)};
    } catch (_) {
      return {};
    }
  }

  Future<void> skip(String step) async {
    final next = {...?state.asData?.value, step};
    state = AsyncData(next);
    try {
      await ref
          .read(secureStorageProvider)
          .write(key: _key, value: next.join('\n'));
    } catch (_) {
      // Not saved only means it is asked once more.
    }
  }
}

class _Step {
  const _Step({
    required this.key,
    required this.kind,
    required this.title,
    required this.sub,
    required this.yes,
    required this.onYes,
    this.no = '',
    this.onNo,
  });
  final String key;
  final String kind;
  final String title;
  final String sub;
  final String yes;
  final VoidCallback onYes;
  final String no;
  final VoidCallback? onNo;
}

/// The one thing worth doing next, instead of a wall of forms. Everything
/// here can be skipped, and stays reachable under Bookings.
class NextStepCard extends ConsumerWidget {
  const NextStepCard({
    super.key,
    required this.plan,
    required this.onSort,
    required this.onDates,
    required this.onInvite,
    required this.onChecks,
  });
  final PlanView plan;
  final void Function(PlanTodo todo, {required bool booked}) onSort;
  final VoidCallback onDates;
  final VoidCallback onInvite;
  final VoidCallback onChecks;

  List<_Step> get _steps {
    String nights(int n) => '$n ${n == 1 ? 'night' : 'nights'}';
    final flights = plan.todo.where((t) => t.kind == 'Flight').toList();
    final visa = plan.checks
        .where((c) => c.urgent && !c.done && !c.optional)
        .firstOrNull;
    final land = flights.where((t) => t.byLand).firstOrNull;
    return [
      if (land != null)
        _Step(
          // Asked again once a way is picked, and again for the way home.
          key: 'travel-${land.leg}-${land.mode}',
          kind: land.mark,
          title: switch ((land.leg, land.mode)) {
            ('home', '') => 'How are you getting home?',
            ('home', final mode) =>
              'Is your ${mode.toLowerCase()} home booked?',
            (_, '') => 'How are you getting to ${land.place}?',
            (_, final mode) =>
              'Is your ${mode.toLowerCase()} to ${land.place} booked?',
          },
          sub: land.mode.isEmpty
              ? 'Flight, train, bus, your own car or a taxi'
              : plan.answers.dayLabel(land.day),
          yes: land.mode.isEmpty ? 'Pick a way' : 'Yes, booked',
          onYes: () => onSort(land, booked: true),
          no: 'Not yet',
          onNo: land.mode.isEmpty ? null : () => onSort(land, booked: false),
        )
      else if (flights.isNotEmpty)
        _Step(
          key: 'flights',
          kind: 'Flight',
          title: flights.length > 1 || flights.first.place != 'home'
              ? 'Are your flights booked?'
              : 'Is your flight home booked?',
          sub: [
            for (final f in flights)
              '${f.place == 'home' ? 'Home' : 'To ${f.place}'}: ${plan.answers.dayLabel(f.day)}',
          ].join(' · '),
          yes: 'Yes, booked',
          onYes: () => onSort(flights.first, booked: true),
          no: 'Not yet',
          onNo: () => onSort(flights.first, booked: false),
        ),
      for (final t in plan.todo.where((t) => t.kind == 'Stay'))
        _Step(
          key: 'stay-${t.place}-${t.day}',
          kind: 'Stay',
          title: 'Is your stay in ${t.place} booked?',
          sub:
              '${nights(t.nights)} from ${plan.answers.dayLabel(t.day)}${t.nightBefore ? ', so your room is ready when you land' : ''}',
          yes: 'Yes, booked',
          onYes: () => onSort(t, booked: true),
          no: 'Not yet',
          onNo: () => onSort(t, booked: false),
        ),
      if (plan.summary.share.role == 'owner' &&
          !plan.summary.share.shared &&
          plan.summary.travellers > 1)
        _Step(
          key: 'invite',
          kind: 'People',
          title: 'Plan it with the others',
          sub: 'Send a link. They see the trip and can add to it.',
          yes: 'Invite',
          onYes: onInvite,
        ),
      for (final t in plan.todo.where((t) => t.kind == 'Move'))
        _Step(
          key: 'move-${t.from}-${t.place}-${t.day}',
          kind: 'Commute',
          title: 'Is ${t.from} to ${t.place} booked?',
          sub: t.overnight
              ? 'You travel in the night of ${plan.answers.dayLabel(t.day)}'
              : 'You move on ${plan.answers.dayLabel(t.day)}',
          yes: 'Yes, booked',
          onYes: () => onSort(t, booked: true),
          no: 'See ways',
          onNo: () => onSort(t, booked: false),
        ),
      if (plan.summary.flexible)
        _Step(
          key: 'dates',
          kind: 'Dates',
          title: 'Know your dates now?',
          sub: 'Your days get real dates. Nothing else changes.',
          yes: 'Set dates',
          onYes: onDates,
        ),
      if (visa != null)
        _Step(
          key: 'check-${visa.id}',
          kind: 'Visa',
          title: visa.title,
          sub: visa.sub,
          yes: 'See the steps',
          onYes: onChecks,
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = plan.summary.id;
    final skipped = ref.watch(skippedStepsProvider(id)).asData?.value;
    // Wait for what was skipped, or a skipped question flashes by.
    if (skipped == null) return const SizedBox.shrink();
    final steps = _steps.where((s) => !skipped.contains(s.key)).toList();
    if (steps.isEmpty) return const SizedBox.shrink();
    final s = steps.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: HueCard(
          key: ValueKey(s.key),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  switch (s.kind) {
                    'People' => const _Mark(Icons.group_add_outlined),
                    'Dates' => const _Mark(Icons.calendar_month_outlined),
                    'Visa' => const _Mark(Icons.badge_outlined),
                    _ => KindMark(s.kind, size: 42),
                  },
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          style: Hue.body(
                            16,
                            weight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        if (s.sub.isNotEmpty)
                          Text(
                            s.sub,
                            style: Hue.body(13, color: Hue.muted, height: 1.35),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: s.onYes,
                      style: _style(Hue.panel, Colors.white),
                      child: Text(s.yes),
                    ),
                  ),
                  if (s.onNo != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: s.onNo,
                        style: _style(Hue.sand, Hue.ink),
                        child: Text(s.no),
                      ),
                    ),
                  ],
                ],
              ),
              TextButton(
                onPressed: () =>
                    ref.read(skippedStepsProvider(id).notifier).skip(s.key),
                child: Text(
                  'Skip for now',
                  style: Hue.body(
                    13,
                    color: Hue.ink2,
                  ).copyWith(decoration: TextDecoration.underline),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ButtonStyle _style(Color bg, Color fg) => FilledButton.styleFrom(
    backgroundColor: bg,
    foregroundColor: fg,
    minimumSize: const Size(0, 46),
    textStyle: Hue.body(14, weight: FontWeight.w700),
  );
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: Hue.mint,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, color: Hue.green, size: 22),
  );
}
