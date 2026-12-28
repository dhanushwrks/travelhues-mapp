import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import 'getting_there.dart';
import 'new_trip_screen.dart';
import 'on_the_way.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'pro.dart';
import 'travel_booking.dart';
import 'writing_page.dart';

/// The draft on screen, with the answers it was made from. Kept alive so it
/// survives sign-in.
final aiDraftProvider =
    NotifierProvider<AiDraftController, ({Draft draft, String made})?>(
      AiDraftController.new,
    );

class AiDraftController extends Notifier<({Draft draft, String made})?> {
  @override
  ({Draft draft, String made})? build() => null;

  /// They went to sign in so that Niya can write it: she is asked on return.
  bool askOnReturn = false;

  void set(({Draft draft, String made})? next) {
    askOnReturn = false;
    state = next;
  }
}

/// Changes to offer for a draft: a beach day or fewer temples only when it
/// has some.
List<String> changesFor(Draft d) {
  final text = [
    d.headline,
    d.summary,
    for (final day in d.days)
      for (final i in day.items) '${i.title} ${i.sub}',
  ].join(' ').toLowerCase();
  return [
    'Slower mornings',
    'More food stops',
    if (RegExp(r'\bbeach(es)?\b').hasMatch(text)) 'One more beach day',
    if (RegExp(r'\b(temples?|pagodas?|shrines?|wat)\b').hasMatch(text))
      'Fewer temples',
  ];
}

/// Plan with AI: writes a day-by-day plan from the answers right away, takes
/// changes, and saves it.
class AiPlanScreen extends ConsumerStatefulWidget {
  const AiPlanScreen({super.key, this.forCreator = false});

  /// A creator makes a trip to publish.
  final bool forCreator;

  @override
  ConsumerState<AiPlanScreen> createState() => _AiPlanScreenState();
}

class _AiPlanScreenState extends ConsumerState<AiPlanScreen> {
  final _change = TextEditingController();

  /// '' idle, `new` writing a plan, `change` changing one, `save` saving.
  String busy = '';
  Object? error;

  @override
  void initState() {
    super.initState();
    final held = ref.read(aiDraftProvider);
    final asked =
        ref.read(aiDraftProvider.notifier).askOnReturn &&
        ref.read(sessionProvider).value != null;
    if (held == null || held.made != _signature || asked) {
      busy = 'new';
      Future.microtask(() {
        if (mounted) _write();
      });
    }
  }

  String get _signature => jsonEncode(ref.read(newTripProvider).toJson());

  Draft? get _draft {
    final held = ref.watch(aiDraftProvider);
    return held != null && held.made == _signature ? held.draft : null;
  }

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  Future<void> _write({Draft? current, String change = ''}) async {
    if (ref.read(newTripProvider).destination.isEmpty) {
      return setState(() => busy = '');
    }
    FocusScope.of(context).unfocus();
    ref.read(aiDraftProvider.notifier).askOnReturn = false;
    setState(() {
      busy = change.isEmpty ? 'new' : 'change';
      error = null;
    });
    final made = _signature;
    try {
      final repo = ref.read(plannerRepositoryProvider);
      final asked = ref.read(newTripProvider);
      final answers = widget.forCreator && asked.month.isEmpty
          ? asked.copyWith(month: 'any month')
          : asked;
      final clock = Stopwatch()..start();
      var draft = await repo.draft(answers, current: current, change: change);
      // Niya is sometimes busy for a moment: ask once more before
      // settling for the standard plan, unless that already took long.
      if (!draft.fromAi &&
          draft.stopped == null &&
          change.isEmpty &&
          clock.elapsed.inSeconds < 15) {
        final again = await repo.draft(answers);
        if (again.fromAi) draft = again;
      }
      // The way they picked stays, whatever else changes.
      final (there, home) = (current?.there?.mode, current?.home?.mode);
      if (there != null && home != null) {
        draft = draft.copyWith(
          there: draft.there?.pick(there),
          home: draft.home?.pick(home),
        );
      }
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
    // Signing in to save keeps this plan.
    ref.read(aiDraftProvider.notifier).askOnReturn = false;
    setState(() => busy = 'save');
    // Saving clears the answers.
    final been = ref.read(newTripProvider).isPast;
    final id = await createPlan(
      context,
      ref,
      mode: 'ai',
      route: d.stops,
      drafted: d.toItems(),
      journey: widget.forCreator ? const {} : d.journey,
      forCreator: widget.forCreator,
    );
    if (id != null) ref.read(aiDraftProvider.notifier).set(null);
    if (!mounted) return;
    // The questions open the planner in their own place.
    if (id != null && widget.forCreator) return context.pop(id);
    if (id != null && d.fromAi && !been) {
      await offerPro(
        context,
        ref,
        why: 'Your trip is saved. With Pro, the next one also learns from creators who went there.',
      );
      if (!mounted) return;
    }
    setState(() => busy = '');
    if (id != null) context.go('/trips/plan/$id');
  }

  void _dropItem(Draft d, int day, DraftItem item) =>
      ref.read(aiDraftProvider.notifier).set((
        made: _signature,
        draft: d.copyWith(
          days: [
            for (final row in d.days) row.n != day ? row : row.without(item),
          ],
        ),
      ));

  /// The way home follows the way there: a car they took has to come back.
  void _travel(Draft d, String mode, {required bool there}) =>
      ref.read(aiDraftProvider.notifier).set((
        made: _signature,
        draft: d.copyWith(
          there: there ? d.there?.pick(mode) : null,
          home: d.home?.pick(mode),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    final d = _draft;
    // This page can stay open under the sign-in page: ask once it is back.
    if (busy.isEmpty &&
        ref.read(aiDraftProvider.notifier).askOnReturn &&
        ref.watch(sessionProvider).value != null &&
        (ModalRoute.isCurrentOf(context) ?? true)) {
      busy = 'new';
      Future.microtask(() {
        if (mounted) _write();
      });
    }
    final writing = busy == 'new' || busy == 'change';
    return AnimatedSwitcher(
      duration: HueMotion.of(context, const Duration(milliseconds: 420)),
      child: KeyedSubtree(
        key: ValueKey(writing),
        child: writing
            ? WritingPage(
                answers: a,
                change: busy == 'change' ? _change.text.trim() : '',
              )
            : d == null
            ? _failed(a)
            : _review(a, d),
      ),
    );
  }

  Widget _failed(Answers a) => HuePage(
    back: true,
    title: a.destination.isEmpty ? 'Plan a trip' : 'Trip to ${a.where}',
    children: [
      if (a.destination.isEmpty)
        HueButton(
          'Start a new trip',
          onPressed: () => widget.forCreator && context.canPop()
              ? context.pop()
              : context.go('/trips/new'),
        )
      else
        HueError(error: error ?? '', onRetry: () => _write()),
    ],
  );

  /// Why this is not Niya's plan, and what they can do about it.
  List<Widget> _standard(Draft d, bool been) {
    final stop = d.stopped;
    final signedIn = ref.watch(sessionProvider).value != null;
    final why = stop == null
        ? 'Niya is not available right now.'
        : stop.signIn && signedIn
        ? 'You are signed in now, so Niya can write this for you.'
        : stop.message;
    return [
      HueCard(
        color: Hue.blush,
        child: Text(
          been
              ? '$why ${d.summary}'
              : '$why This is our standard plan from your answers. It does not use what you wrote. ${d.summary}',
          style: Hue.body(14, color: Hue.rust, height: 1.5),
        ),
      ),
      if (stop != null && stop.signIn && !signedIn)
        HueButton(
          'Sign in and ask Niya',
          secondary: true,
          onPressed: () {
            ref.read(aiDraftProvider.notifier).askOnReturn = true;
            signInFirst(context);
          },
        )
      else
        HueButton('Ask Niya again', secondary: true, onPressed: () => _write()),
      if (stop != null && stop.pro)
        const ProLine(
          text: 'Twice as many plans and questions a day with Pro',
          why: 'Your plans for today are used up. Pro gives you twice as many.',
        ),
    ];
  }

  Widget _review(Answers a, Draft d) => HuePage(
    back: true,
    title: d.headline,
    sub: d.stops
        .map(
          (s) => s.nights == 0
              ? '${s.place} for the day'
              : '${s.place} ${nightsText(s.nights)}',
        )
        .join(' · '),
    footer: HueButton(
      widget.forCreator ? 'Use this plan' : 'Save this trip',
      busy: busy == 'save',
      onPressed: busy.isEmpty ? () => _save(d) : null,
    ),
    children: [
      if (!d.fromAi)
        ..._standard(d, a.isPast)
      else ...[
        HueCard(
          color: Hue.mint,
          child: Text(
            d.summary,
            style: Hue.body(14, color: Hue.green, height: 1.5),
          ),
        ),
        if (d.wishes.isNotEmpty) _WishesCard(wishes: d.wishes, been: a.isPast),
        if (d.question.isNotEmpty)
          HueCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.question, style: Hue.body(15, weight: FontWeight.w700)),
                const SizedBox(height: 10),
                HueChipWrap(
                  options: d.options,
                  isSelected: (_) => false,
                  onTap: (o) {
                    if (busy.isEmpty) {
                      _write(current: d, change: '${d.question} $o');
                    }
                  },
                ),
              ],
            ),
          ),
        if (d.inspiredBy.isNotEmpty) _CreditsCard(credits: d.inspiredBy),
        HueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                a.isPast ? 'Is this how it went?' : 'Want something different?',
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              // Nobody but them knows what is missing.
              if (!a.isPast) ...[
                HueChipWrap(
                  options: changesFor(d),
                  isSelected: (c) => _change.text == c,
                  onTap: (c) => setState(() => _change.text = c),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _change,
                onChanged: (_) => setState(() {}),
                minLines: 1,
                maxLines: 3,
                maxLength: 500,
                style: Hue.body(14),
                decoration: tripInput(
                  a.isPast
                      ? 'Say what is missing or did not happen'
                      : 'Or say it your way',
                ).copyWith(
                  suffixIcon: VoiceButton(
                    controller: _change,
                    maxLength: 500,
                    onChanged: () => setState(() {}),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              HueButton(
                a.isPast ? 'Change my days' : 'Change my plan',
                icon: Icons.auto_awesome_rounded,
                secondary: true,
                onPressed: _change.text.trim().isEmpty || busy.isNotEmpty
                    ? null
                    : () => _write(current: d, change: _change.text.trim()),
              ),
            ],
          ),
        ),
      ],
      for (final day in d.days)
        _DayCard(
          day: day,
          been: a.isPast,
          onRemove: (i) => _dropItem(d, day.n, i),
          there: day.n == 1 && !widget.forCreator ? d.there : null,
          home: day.last && !widget.forCreator ? d.home : null,
          onTravel: (mode, {required there}) => _travel(d, mode, there: there),
        ),
      Text(
        a.isPast
            ? d.fromAi
                  ? 'Written by Niya, our AI. Take out what you did not do.'
                  : 'You can add to your days once the trip is saved.'
            : d.fromAi
            ? 'Written by Niya, our AI. Travel times are estimates. Check them, and opening days, before you go.'
            : 'Check opening days and times before you go.',
        style: Hue.body(12, color: Hue.muted),
      ),
    ],
  );
}

/// Thanks the creators whose trips Niya learned from; a tap opens their page.
class _CreditsCard extends StatelessWidget {
  const _CreditsCard({required this.credits});
  final List<DraftCredit> credits;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Inspired by', style: Hue.body(15, weight: FontWeight.w700)),
        for (final c in credits)
          InkWell(
            onTap: () => context.push('/u/${c.username}'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  HueAvatar(name: c.name, image: c.avatarUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${c.name}\n${c.title}',
                      style: Hue.body(13.5, height: 1.4),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: Hue.muted),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// What Niya read in their words, and whether the plan has it.
class _WishesCard extends StatelessWidget {
  const _WishesCard({required this.wishes, required this.been});
  final bool been;
  final List<DraftWish> wishes;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          been ? 'What you told us' : 'What you asked for',
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        for (final w in wishes.where((w) => w.wish.isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                switch (w.met) {
                  'yes' => Icon(
                    Icons.check_circle_rounded,
                    size: 19,
                    color: Hue.green,
                    semanticLabel: 'In the plan',
                  ),
                  'partly' => Icon(
                    Icons.timelapse_rounded,
                    size: 19,
                    color: Hue.muted,
                    semanticLabel: 'Partly in the plan',
                  ),
                  _ => Icon(
                    Icons.cancel_outlined,
                    size: 19,
                    color: Hue.warn,
                    semanticLabel: 'Not in the plan',
                  ),
                },
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        // Their own words often start small.
                        '${w.wish.substring(0, 1).toUpperCase()}${w.wish.substring(1)}',
                        style: Hue.body(14, weight: FontWeight.w600),
                      ),
                      if (w.note.isNotEmpty)
                        Text(
                          w.note,
                          style: Hue.body(12, color: Hue.muted, height: 1.35),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.onRemove,
    required this.onTravel,
    this.there,
    this.home,
    this.been = false,
  });

  /// It has already happened.
  final bool been;

  /// The day starts with the way there, or ends with the way home.
  final DraftLeg? there;
  final DraftLeg? home;
  final void Function(String mode, {required bool there}) onTravel;
  final DraftDay day;
  final ValueChanged<DraftItem> onRemove;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.fromLTRB(16, 16, 6, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            'Day ${day.n}',
            if (day.label != 'Day ${day.n}') day.label,
            if (day.home) 'Home' else day.place,
            if (day.trips.isNotEmpty)
              'day trip to ${joinNames([for (final t in day.trips) t.place])}',
          ].join(' · '),
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (there case final leg?)
          JourneyRow(
            leg: leg,
            there: true,
            leaving: day.home,
            onPick: (m) => onTravel(m, there: true),
          ),
        if (day.items.isEmpty && home == null && !day.home)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              been
                  ? 'Nothing here yet'
                  : day.last
                  ? 'Pack and head home'
                  : 'Free day',
              style: Hue.body(13, color: Hue.muted),
            ),
          ),
        HueRows(
          children: [
            for (final (n, i) in day.items.indexed)
              Column(
                key: ValueKey(
                  '${i.title} ${day.items.take(n).where((x) => x.title == i.title).length}',
                ),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (i.way.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 46,
                        right: 8,
                        top: 4,
                      ),
                      child: Text(
                        i.way,
                        style: Hue.body(12, color: Hue.muted, height: 1.35),
                      ),
                    ),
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
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                i.title,
                                style: Hue.body(14, weight: FontWeight.w600),
                              ),
                              if (i.sub.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  i.sub,
                                  style: Hue.body(
                                    12,
                                    color: Hue.muted,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                              if (i.unsure) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'We could not match this on the map',
                                  style: Hue.body(
                                    12,
                                    color: Hue.warn,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove ${i.title}',
                        icon: Icon(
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
          ],
        ),
        if (day.overnight.isNotEmpty && !day.home)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 8, bottom: 6),
            child: NightOnTheWay(to: day.overnight),
          ),
        if (home case final leg?)
          JourneyRow(
            leg: leg,
            there: false,
            onPick: (m) => onTravel(m, there: false),
          ),
      ],
    ),
  );
}
