import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'new_trip_screen.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart';

/// The draft on screen, with the answers it was made from. Kept alive so it
/// survives sign-in.
final aiDraftProvider =
    NotifierProvider<AiDraftController, ({Draft draft, String made})?>(
      AiDraftController.new,
    );

class AiDraftController extends Notifier<({Draft draft, String made})?> {
  @override
  ({Draft draft, String made})? build() => null;

  void set(({Draft draft, String made})? next) => state = next;
}

const _starters = [
  'First time there',
  'Slow mornings',
  'Vegetarian food',
  'One big day trip',
  'Away from crowds',
  'A cooking class',
  'Sunset spots',
];

const _changes = [
  'Slower mornings',
  'More food stops',
  'One more beach day',
  'Fewer temples',
];

/// Plan with AI: say what the trip should be, get a day-by-day plan, ask for
/// changes, save it.
class AiPlanScreen extends ConsumerStatefulWidget {
  const AiPlanScreen({super.key});

  @override
  ConsumerState<AiPlanScreen> createState() => _AiPlanScreenState();
}

class _AiPlanScreenState extends ConsumerState<AiPlanScreen> {
  late final _brief = TextEditingController(
    text: ref.read(newTripProvider).brief,
  );
  final _change = TextEditingController();

  /// '' idle, `new` writing a plan, `change` changing one, `save` saving.
  String busy = '';
  Object? error;

  String get _signature => jsonEncode(ref.read(newTripProvider).toJson());

  Draft? get _draft {
    final held = ref.watch(aiDraftProvider);
    return held != null && held.made == _signature ? held.draft : null;
  }

  @override
  void dispose() {
    _brief.dispose();
    _change.dispose();
    super.dispose();
  }

  void _setBrief(String value) => ref
      .read(newTripProvider.notifier)
      .set(ref.read(newTripProvider).copyWith(brief: value.trim()));

  void _addStarter(String text) {
    final now = _brief.text.trim();
    if (now.toLowerCase().contains(text.toLowerCase())) return;
    _brief.text = now.isEmpty
        ? '$text. '
        : '$now${now.endsWith('.') ? '' : '.'} $text. ';
    _brief.selection = TextSelection.collapsed(offset: _brief.text.length);
    _setBrief(_brief.text);
  }

  Future<void> _write({Draft? current, String change = ''}) async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = change.isEmpty ? 'new' : 'change';
      error = null;
    });
    final made = _signature;
    try {
      final draft = await ref
          .read(plannerRepositoryProvider)
          .draft(ref.read(newTripProvider), current: current, change: change);
      ref.read(aiDraftProvider.notifier).set((draft: draft, made: made));
      _change.clear();
    } catch (e) {
      if (!mounted) return;
      // A failed change leaves the draft as it is.
      change.isEmpty
          ? setState(() => error = e)
          : hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => busy = '');
    }
  }

  Future<void> _save(Draft d) async {
    setState(() => busy = 'save');
    final id = await createPlan(
      context,
      ref,
      mode: 'ai',
      route: d.stops,
      drafted: d.toItems(),
    );
    if (id != null) ref.read(aiDraftProvider.notifier).set(null);
    if (!mounted) return;
    setState(() => busy = '');
    if (id != null) context.go('/trips/plan/$id');
  }

  void _dropItem(Draft d, int day, DraftItem item) =>
      ref.read(aiDraftProvider.notifier).set((
        made: _signature,
        draft: Draft(
          fromAi: d.fromAi,
          headline: d.headline,
          summary: d.summary,
          stops: d.stops,
          days: [
            for (final row in d.days)
              row.n != day
                  ? row
                  : DraftDay(
                      n: row.n,
                      dow: row.dow,
                      num: row.num,
                      label: row.label,
                      place: row.place,
                      last: row.last,
                      items: [...row.items]..remove(item),
                    ),
          ],
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    final d = _draft;
    if (busy == 'new') return _Writing(answers: a);
    return d == null ? _ask(a) : _review(a, d);
  }

  Widget _ask(Answers a) => HuePage(
    back: true,
    title: 'Tell us about your trip',
    sub: 'Write it like you would to a friend. We plan around it.',
    footer: SkipFooter(
      label: 'Skip, just use my answers',
      onSkip: _brief.text.trim().isEmpty ? () => _write() : null,
      child: HueButton(
        'Build my itinerary',
        icon: Icons.auto_awesome_rounded,
        onPressed: _brief.text.trim().isEmpty ? null : () => _write(),
      ),
    ),
    children: [
      if (error != null) HueError(error: error!, onRetry: () => _write()),
      TextField(
        controller: _brief,
        onChanged: (v) => setState(() => _setBrief(v)),
        minLines: 7,
        maxLines: 12,
        maxLength: 1500,
        textCapitalization: TextCapitalization.sentences,
        style: Hue.body(15, height: 1.5),
        decoration: tripInput(
          'It is our first time in ${a.destination}. We want two slow beach days, great street food and one boat trip. No early starts, please.',
        ).copyWith(hintMaxLines: 6),
      ),
      Text('TAP TO ADD', style: Hue.label()),
      HueChipWrap(
        options: _starters,
        isSelected: (s) => _brief.text.toLowerCase().contains(s.toLowerCase()),
        onTap: (s) => setState(() => _addStarter(s)),
      ),
      Text('WE ALSO USE YOUR ANSWERS', style: Hue.label()),
      HueCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (label, value) in [
              (
                'Where',
                a.areas.isEmpty
                    ? '${a.destination}, places up to us'
                    : a.areas.map((x) => x.name).join(', '),
              ),
              ('When', '${a.when}${a.specific ? ', ${a.tripDays} days' : ''}'),
              ('Who', '${a.who}, ${a.people}'),
              (
                'Style',
                [
                  a.budget,
                  a.pace.toLowerCase(),
                  ...a.interests.map((i) => i.toLowerCase()),
                ].join(', '),
              ),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 58,
                      child: Text(label, style: Hue.body(13, color: Hue.muted)),
                    ),
                    Expanded(
                      child: Text(
                        value,
                        style: Hue.body(13, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _review(Answers a, Draft d) => HuePage(
    back: true,
    onBack: () => ref.read(aiDraftProvider.notifier).set(null),
    title: d.headline,
    sub: d.stops
        .map(
          (s) => '${s.place} ${s.nights} ${s.nights == 1 ? 'night' : 'nights'}',
        )
        .join(' · '),
    footer: HueButton(
      'Use this plan',
      busy: busy == 'save',
      onPressed: busy.isEmpty ? () => _save(d) : null,
    ),
    children: [
      HueCard(
        color: d.fromAi ? Hue.mint : Hue.blush,
        child: Text(
          d.fromAi
              ? d.summary
              : 'The trip assistant is not available right now, so this is our standard plan from your answers. It does not use what you wrote. ${d.summary}',
          style: Hue.body(
            14,
            color: d.fromAi ? Hue.green : Hue.rust,
            height: 1.5,
          ),
        ),
      ),
      if (!d.fromAi)
        HueButton(
          'Try the assistant again',
          secondary: true,
          onPressed: () => _write(),
        ),
      if (d.fromAi)
        HueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Want something different?',
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              HueChipWrap(
                options: _changes,
                isSelected: (c) => _change.text == c,
                onTap: (c) => setState(() => _change.text = c),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _change,
                onChanged: (_) => setState(() {}),
                minLines: 1,
                maxLines: 3,
                maxLength: 500,
                style: Hue.body(14),
                decoration: tripInput('Or say it your way'),
              ),
              const SizedBox(height: 10),
              HueButton(
                'Change my plan',
                icon: Icons.auto_awesome_rounded,
                secondary: true,
                busy: busy == 'change',
                onPressed: _change.text.trim().isEmpty || busy.isNotEmpty
                    ? null
                    : () => _write(current: d, change: _change.text.trim()),
              ),
            ],
          ),
        ),
      for (final day in d.days)
        _DayCard(day: day, onRemove: (i) => _dropItem(d, day.n, i)),
      Text(
        d.fromAi
            ? 'Written by AI. Check opening days and times before you go.'
            : 'Check opening days and times before you go.',
        style: Hue.body(12, color: Hue.muted),
      ),
    ],
  );
}

/// Shown while the itinerary is written; says honestly how long it can take.
class _Writing extends StatefulWidget {
  const _Writing({required this.answers});
  final Answers answers;

  @override
  State<_Writing> createState() => _WritingState();
}

class _WritingState extends State<_Writing> {
  late final Timer _timer;
  int _at = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => setState(() => _at++),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lines = [
      'Reading what you want from the trip',
      'Putting the places in order',
      'Choosing things to do each day',
      'Still going. It can take up to a minute',
    ];
    return HuePage(
      back: true,
      title: 'Planning ${widget.answers.destination}',
      sub: lines[_at.clamp(0, lines.length - 1)],
      children: const [
        HueLoading(height: 90),
        HueLoading(height: 150),
        HueLoading(height: 150),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.onRemove});
  final DraftDay day;
  final ValueChanged<DraftItem> onRemove;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.fromLTRB(14, 14, 6, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            'Day ${day.n}',
            if (day.label != 'Day ${day.n}') day.label,
            day.place,
          ].join(' · '),
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        if (day.items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              day.last ? 'Pack and head home' : 'Free day',
              style: Hue.body(13, color: Hue.muted),
            ),
          ),
        for (final i in day.items)
          Row(
            children: [
              SizedBox(
                width: 46,
                child: Text(
                  i.time,
                  style: Hue.body(
                    12,
                    weight: FontWeight.w600,
                    color: Hue.muted,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.title,
                        style: Hue.body(14, weight: FontWeight.w600),
                      ),
                      if (i.sub.isNotEmpty)
                        Text(
                          i.sub,
                          style: Hue.body(12, color: Hue.muted, height: 1.35),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove ${i.title}',
                icon: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Hue.faint,
                ),
                onPressed: () => onRemove(i),
              ),
            ],
          ),
      ],
    ),
  );
}
